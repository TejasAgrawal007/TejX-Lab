FROM public.ecr.aws/d3j8x8q7/olympus-base-go:latest
WORKDIR /app
COPY . .

# Bazel generates part of the Go source tree. The project publishes that tree for each upstream revision.
ENV PATH=/opt/go/bin:/opt/gvisor-tools:$PATH \
    GOPATH=/opt/go-deps GOMODCACHE=/opt/go-deps/pkg/mod CGO_ENABLED=0 GOTOOLCHAIN=local TMPDIR=/tmp
RUN <<'SETUP'
set -eu
apt-get update
# QEMU runs the nested sandbox in software. A distro kernel supplies the Linux host ABI.
case "$(. /etc/os-release && echo "$ID")" in
    ubuntu) kernel_package=linux-image-virtual ;;
    debian) kernel_package=linux-image-amd64 ;;
    *) echo "Unsupported distribution for the test kernel" >&2; exit 1 ;;
esac
DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends build-essential pkg-config erofs-utils libabsl-dev libgmock-dev libgtest-dev qemu-system-x86 seabios busybox-static cpio "$kernel_package"
mkdir -p /opt/gvisor-tools
for kernel in /boot/vmlinuz-*; do install -m 644 "$kernel" /opt/gvisor-tools/linux; done
rm -rf /var/lib/apt/lists/*
# The published Go tree for this revision declares go 1.27.4 in its go.mod, newer than the base image's Go,
# and GOTOOLCHAIN=local forbids a download at run time, so the matching toolchain is installed here.
curl -fsSL --retry 3 https://go.dev/dl/go1.27.4.linux-amd64.tar.gz -o /tmp/go.tgz
echo '7226736c2339719cda28fbf3a54d71aa63bcefe376e98cef00034268dab24840  /tmp/go.tgz' | sha256sum -c -
tar -xzf /tmp/go.tgz -C /opt
rm /tmp/go.tgz
mkdir -p /opt/gvisor-go /opt/gvisor-tools /out /tmp/fetch
cd /tmp/fetch
printf 'module fetch\n\ngo 1.27.4\n\nrequire gvisor.dev/gvisor v0.0.0-20261222024547-388698c138db\n' > go.mod
printf '%s\n' 'gvisor.dev/gvisor v0.0.0-20261222024547-388698c138db h1:HUjxMLMKd3tp1uL19MDUp/P42QrQtehTBV99DpcLjIQ=' \
    'gvisor.dev/gvisor v0.0.0-20261222024547-388698c138db/go.mod h1:2T4XTpGWbAVdUNA38xaMg0wMir9CK7GSMyYXcudHy98=' > go.sum
GOMODCACHE=/tmp/fetch/cache GOFLAGS=-modcacherw go mod download gvisor.dev/gvisor
cp -a "$(GOMODCACHE=/tmp/fetch/cache go list -m -f '{{.Dir}}' gvisor.dev/gvisor)/." /opt/gvisor-go/
cd /
rm -rf /tmp/fetch
chmod -R u+w /opt/gvisor-go
cd /opt/gvisor-go
go mod download
go build -buildvcs=false -mod=readonly -o /opt/gvisor-tools/goimports golang.org/x/tools/cmd/goimports
cd /app
go build -buildvcs=false -mod=readonly -o /opt/gvisor-tools/stateify ./tools/go_stateify
go build -buildvcs=false -mod=readonly -o /opt/gvisor-tools/gomarshal ./tools/go_marshal
go build -buildvcs=false -mod=readonly -o /opt/gvisor-tools/go-generics ./tools/go_generics
go build -buildvcs=false -mod=readonly -o /opt/gvisor-tools/go-merge ./tools/go_generics/go_merge
cp pkg/sync/locking/locking.bzl /opt/gvisor-tools/locking.bzl
chmod a+r /opt/gvisor-tools/locking.bzl
chown -R 1000:1000 /app
chmod -R u+rwX,go+rX /app
chmod 1777 /out
git config --system --add safe.directory /app
# gvisor-go below compiles every invocation in a fresh copy of the tree with its own GOCACHE, so a build cache
# left here would never be read; only the helper binaries above are kept.
go clean -cache
cat > /opt/gvisor-tools/gvisor-go-templates <<'PYTHON_TOOL'
#!/usr/bin/env python3
"""Materialize the checkout's Go template declarations for the generated export."""
import ast
import pathlib
import subprocess
import sys
import tempfile

checkout, pin, package, destination = sys.argv[1:]
checkout, destination = pathlib.Path(checkout), pathlib.Path(destination)


def declarations(text, names):
    for statement in ast.parse(text).body:
        call = getattr(statement, 'value', None)
        if isinstance(call, ast.Call) and isinstance(call.func, ast.Name) and call.func.id in names:
            yield call.func.id, {kw.arg: ast.literal_eval(kw.value) for kw in call.keywords}


rules = {'go_template_instance', 'declare_mutex', 'declare_rwmutex'}
with tempfile.TemporaryDirectory() as temporary:
    merged = pathlib.Path(temporary, 'template.go')
    for build_name in ('BUILD', 'BUILD.bazel'):
        build_path = pathlib.Path(package, build_name)
        before = subprocess.run(['git', '-C', checkout, 'show', f'{pin}:{build_path}'], capture_output=True, text=True)
        previous = {d['out']: (kind, d) for kind, d in declarations(before.stdout, rules)}
        current_path = checkout / build_path
        current_text = current_path.read_text() if current_path.exists() else ''
        current = {d['out']: (kind, d) for kind, d in declarations(current_text, rules)}
        library_rules = [ast.get_source_segment(current_text, statement) for statement in ast.parse(current_text).body
                         if isinstance(getattr(statement, 'value', None), ast.Call)
                         and getattr(statement.value.func, 'id', '') not in rules | {'go_test'}]
        for removed in previous.keys() - current.keys():
            (destination / removed).unlink(missing_ok=True)
        for output, (kind, definition) in current.items():
            # Like Bazel, generate only outputs that a library or binary of this BUILD file lists.
            if not any(f'"{output}"' in rule or f'":{definition["name"]}"' in rule for rule in library_rules):
                (destination / output).unlink(missing_ok=True)
                continue
            if previous.get(output) == (kind, definition) and (destination / output).exists():
                continue
            if kind != 'go_template_instance':
                # Use the same generator and lock-name macro as Bazel at this checkout.
                macros = (pathlib.Path(__file__).parent / 'locking.bzl').read_text()
                namespace = {'load': lambda *args: None, 'go_template_instance': lambda **attrs: definition.update(attrs)}
                exec(compile(macros, 'locking.bzl', 'exec'), namespace)
                namespace[kind](**definition)
            template_path, name = definition['template'].split(':')
            src_dir = checkout / (template_path[2:] if template_path.startswith('//') else package)
            template_build = next(src_dir / f for f in ('BUILD', 'BUILD.bazel') if (src_dir / f).exists())
            template = next(d for _, d in declarations(template_build.read_text(), {'go_template'}) if d['name'] == name)
            subprocess.run(['go-merge', f'-o={merged}', *(src_dir / f for f in template['srcs'])], check=True)
            command = ['go-generics', f'-i={merged}', f'-o={destination / output}']
            for attr, flag in [('package', 'p'), ('prefix', 'prefix'), ('suffix', 'suffix')]:
                if definition.get(attr):
                    command.append(f'-{flag}={definition[attr]}')
            for attr, flag in [('types', 't'), ('consts', 'c'), ('imports', 'import'), ('input_substrs', 'in-substr'), ('substrs', 'out-substr')]:
                command.extend(f'-{flag}={key}={value}' for key, value in definition.get(attr, {}).items())
            if definition.get('anon'):
                command.append('-anon')
            subprocess.run(command, check=True)
PYTHON_TOOL
chmod 755 /opt/gvisor-tools/gvisor-go-templates
cat > /usr/local/bin/gvisor-go <<'GO_COMMAND'
#!/usr/bin/env bash
set -euo pipefail
if [[ $# -eq 0 || "$1" == --help ]]; then
    echo 'Usage: gvisor-go <go command> [arguments]'
    echo 'Build edited checkout packages offline, e.g. gvisor-go build ./runsc/boot.'
    echo 'GVISOR_GO_FILES can point to a NUL-delimited list of additional checkout sources.'
    exit 0
fi
checkout=$(git rev-parse --show-toplevel)
cd -- "$checkout"
pin=e0c1beecd5d7871076fd100ded8551f2d5f05cd9
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export GOCACHE=${GOCACHE:-"$work/cache"}
mkdir "$work/src"
cp -a /opt/gvisor-go/. "$work/src/"
git diff --no-renames --name-only -z "$pin" > "$work/paths"
git ls-files --others --exclude-standard -z >> "$work/paths"
if [[ -n "${GVISOR_GO_FILES:-}" ]]; then
    cat -- "$GVISOR_GO_FILES" >> "$work/paths"
fi
declare -A changed_packages=() changed_builds=()
while IFS= read -r -d '' file; do
    case "$file" in
        */BUILD|*/BUILD.bazel) changed_builds["${file%/*}"]=1; changed_packages["${file%/*}"]=1 ;;
        */*.go) changed_packages["${file%/*}"]=1 ;;
    esac
    if [[ -f "$file" ]]; then
        mkdir -p -- "$work/src/$(dirname -- "$file")" || exit 2
        cp -- "$file" "$work/src/$file" || exit 2
    else
        rm -f -- "$work/src/$file" || exit 2
    fi
done < "$work/paths"

generate_package() (
    package_dir=$1
    cd -- "$package_dir" || return 1
    metadata=$(go list -e -find -f '{{.Name}}{{range .GoFiles}}{{printf "\n%s" .}}{{end}}' .) || return 1
    mapfile -t files <<< "$metadata"
    package_name=${files[0]}
    sources=()
    state_outputs=()
    abi_outputs=()
    for file in "${files[@]:1}"; do
        case "$file" in
            *_state_autogen.go) state_outputs+=("$file") ;;
            *_abi_autogen_unsafe.go) abi_outputs+=("$file") ;;
            *) sources+=("$file") ;;
        esac
    done
    rm -f -- "${state_outputs[@]}" "${abi_outputs[@]}" || return 1
    (( ${#sources[@]} )) || return 0
    if (( ${#state_outputs[@]} )) || { grep -q '^// +stateify ' "${sources[@]}" &&
            ! grep -Eqs '^[[:space:]]*stateify[[:space:]]*=[[:space:]]*False' "$checkout/$package_dir/BUILD"; }; then
        output="${package_name}_state_autogen.go"
        "/opt/gvisor-tools/stateify" -fullpkg="${package_dir%/*}/$package_name" -statepkg=gvisor.dev/gvisor/pkg/state \
            -output="$output" -- "${sources[@]}" || return 1
        "/opt/gvisor-tools/goimports" -w "$output" || return 1
    fi
    if (( ${#abi_outputs[@]} )) || grep -Eqs '^[[:space:]]*marshal[[:space:]]*=[[:space:]]*True' "$checkout/$package_dir/BUILD"; then
        "/opt/gvisor-tools/gomarshal" -pkg="$package_name" -output="${package_name}_abi_autogen_unsafe.go" \
            -output_test=/dev/null -output_test_unconditional=/dev/null -- "${sources[@]}" || return 1
    fi
)
cd "$work/src" || exit 2
for package_dir in "${!changed_builds[@]}"; do
    [[ -d "$package_dir" ]] || continue
    gvisor-go-templates "$checkout" "$pin" "$package_dir" "$PWD/$package_dir"
done
for package_dir in "${!changed_packages[@]}"; do
    [[ -d "$package_dir" ]] || continue
    generate_package "$package_dir" || exit 2
done
go "$@"
GO_COMMAND
chmod 755 /usr/local/bin/gvisor-go
cat > /usr/local/bin/gvisor-build-runtime <<'BUILD_RUNTIME'
#!/usr/bin/env bash
set -euo pipefail
output=$(realpath -m "${1:?provide an output directory}")
mkdir -p "$output/gvisor-bin"
gvisor-go build -trimpath -mod=readonly -buildvcs=false -o "$output/" ./runsc ./runsc/cmd/sentry
mv "$output/sentry" "$output/gvisor-bin/gvisor_sentry"
# These freestanding helpers use the flags from runsc/sidecar.bzl.
sidecar() {
    cc -Os -ffreestanding -fno-pie -fno-sanitize=all -fno-stack-protector \
        -fno-asynchronous-unwind-tables -fno-unwind-tables -static -nostdlib \
        -nostartfiles -Wl,--build-id=none,--gc-sections,-n,-s \
        "runsc/$1/$1.c" -o "$output/gvisor-bin/$2"
}
sidecar procumounter gvisor-proc-umounter
sidecar prewarmer gvisor-sentry-prewarmer
sidecar fdparking runsc-fd-parking
chmod 755 "$output/runsc" "$output/gvisor-bin" "$output/gvisor-bin/"*
BUILD_RUNTIME
chmod 755 /usr/local/bin/gvisor-build-runtime
cat > /usr/local/bin/gvisor-run-tests <<'RUN_TESTS'
#!/usr/bin/env bash
set -euo pipefail
runtime=$(realpath "${1:?provide a runtime directory}")
tests=$(realpath "${2:?provide a static Google Test binary}")
filter=${3:?provide a Google Test filter}
report=$(realpath -m "${4:?provide a path for the XML report}")
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/guest"/{proc,dev,sys,tmp,data} "$work/root"/{bin,dev,proc,sys,tmp}
install -m 755 "$tests" "$work/guest/tests"
mkfs.erofs "$work/guest.erofs" "$work/guest" >/dev/null
mv "$work/guest.erofs" "$work/root/"
cp -r "$runtime/gvisor-bin" "$runtime/runsc" "$work/root/"
chmod 755 "$work/root/runsc" "$work/root/gvisor-bin" "$work/root/gvisor-bin/"*
install -m 755 "$(command -v busybox)" "$work/root/bin/busybox"
ln -s busybox "$work/root/bin/sh"
printf '%s\n' "$filter" > "$work/root/filter"
cat > "$work/root/init" <<'GUEST_INIT'
#!/bin/sh
if [ "$0" = /init ]; then
    /bin/busybox mkdir /newroot
    /bin/busybox mount -t tmpfs tmpfs /newroot
    /bin/busybox cp -a /bin /dev /proc /sys /tmp /gvisor-bin /runsc /guest.erofs /filter /newroot/
    /bin/busybox cp /init /newroot/start
    exec /bin/busybox switch_root /newroot /start
fi
/bin/busybox --install -s /bin
export PATH=/bin
mount -t devtmpfs dev /dev
mount -t proc proc /proc
mount -t sysfs sys /sys
mkdir -p /dev/pts
mount -t devpts devpts /dev/pts
mount -t tmpfs tmpfs /tmp
mkdir -p /tmp/log
# The tests write to a directory that is mounted from the guest. Their standard
# input is a pipe that contains "abc" and stays open.
mkdir -m 1777 /tmp/data
# The kernel has started. From here on, a hang or a crash belongs to the solution.
echo booted >/dev/ttyS1
{ printf abc; sleep 1000; } | {
    TEST_TMPDIR=/data /runsc --debug --debug-log=/tmp/log/ --ignore-cgroups --network=none do --force-overlay=false \
        --erofs=/guest.erofs --volume=/tmp/data:/data --cwd=/ /tests "--gtest_filter=$(cat /filter)" \
        --gtest_color=no --gtest_output=xml:/data/report.xml
    result=$?
    if [ "$result" -ne 0 ]; then grep -h -A12 -E 'FATAL ERROR|panic:|fatal error:' /tmp/log/* 2>/dev/null; fi
    # The console loses output on a busy host. This port is written to a file.
    { echo "$result"; cat /tmp/data/report.xml; } >/dev/ttyS1
    sync
    poweroff -f
}
GUEST_INIT
chmod 755 "$work/root/init"
(cd "$work/root" && find . -print0 | cpio --null --create --format=newc --quiet | gzip -1) > "$work/initrd.gz"
# The emulated kernel sometimes hangs while it boots. Only a guest that never booted is started again.
for attempt in 1 2; do
    timeout 180s qemu-system-x86_64 -M pc,accel=tcg -cpu max -m 1024 -smp 2 -nodefaults \
        -display none -serial stdio -serial "file:$work/result" -no-reboot -kernel /opt/gvisor-tools/linux \
        -initrd "$work/initrd.gz" -append 'console=ttyS0 rdinit=/init panic=-1 quiet' \
        | tr -d '\r' || echo "Guest stopped on attempt $attempt." >&2
    if grep -q '^booted' "$work/result"; then break; fi
done
tr -d '\r' < "$work/result" | tail -n +3 > "$report"
result=$(sed -n 2p "$work/result" | tr -d '\r')
# Test failures are in the report. Anything else that stops the guest is an error.
[[ "$result" =~ ^[01]$ && -s "$report" ]] || { echo 'Guest terminated without a test report.' >&2; exit 2; }
RUN_TESTS
chmod 755 /usr/local/bin/gvisor-run-tests
SETUP
ENV GOPROXY=off
CMD ["/bin/bash"]
