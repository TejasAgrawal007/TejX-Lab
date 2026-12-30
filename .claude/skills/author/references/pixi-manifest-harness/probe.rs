// Loads a manifest, applies edits and prints what is left. build.sh compiles it once for each solution, and the cases come
// from a file: records divided by 0x1e, each `id 0x1f file name 0x1f text 0x1f edit;edit`. The answer goes to PROBE_OUT:
// `id 0x1f status 0x1f text after the edits 0x1f what each environment has 0x1f "memory" if the edited manifest differs
// from the reloaded one`. Status: OK, BROKEN (does not load after the edits), NOLOAD, OPERR (an edit was refused), PANIC.
#![allow(clippy::disallowed_methods)]
use pixi_manifest::{
    AssociateProvenance, EnvironmentName, FeatureName, FeaturesExt, HasFeaturesIter, ManifestDocument, ManifestProvenance,
    Manifests, SpecType, Task, WithProvenance, WorkspaceManifest, WorkspaceManifestMut,
};
use pixi_task_resolve::ManifestEnvironment;

fn load(name: &str, text: &str) -> Result<(WithProvenance<WorkspaceManifest>, Vec<String>), String> {
    let provenance = ManifestProvenance::from_path(name.into()).unwrap();
    let loaded = Manifests::from_workspace_source(text.with_provenance(provenance)).map_err(|e| e.to_string())?;
    Ok((loaded.value.workspace, loaded.warnings.iter().map(|w| w.to_string()).collect()))
}

fn describe(manifest: &WithProvenance<WorkspaceManifest>, warnings: &[String]) -> String {
    let mut out = String::new();
    let mut names: Vec<String> = manifest.value.environments.iter().map(|e| e.name.as_str().to_string()).collect();
    names.sort();
    for name in names {
        let e = ManifestEnvironment::named(manifest, &name.parse::<EnvironmentName>().unwrap()).unwrap();
        let features: Vec<_> = e.features().map(|f| f.name.as_str().to_string()).collect();
        let conda: Vec<_> = e.combined_dependencies(None).iter_specs().map(|(n, _)| n.as_source().to_string()).collect();
        let pypi: Vec<_> = e.pypi_dependencies(None).iter_specs().map(|(n, _)| n.as_source().to_string()).collect();
        let mut tasks: Vec<_> = e.tasks(None).into_iter().map(|(n, _)| n.as_str().to_string()).collect();
        tasks.sort();
        out += &format!("{name}: {features:?} conda={conda:?} pypi={pypi:?} tasks={tasks:?}\n");
    }
    let mut all: Vec<_> = manifest.value.features().keys().map(|f| f.to_string()).collect();
    all.sort();
    out += &format!("declared: {all:?}\n");
    for warning in warnings {
        out += &format!("warning: {}\n", warning.lines().next().unwrap_or(""));
    }
    out
}

fn apply(m: &mut WorkspaceManifestMut<'_>, edit: &str) -> Result<(), String> {
    let w: Vec<&str> = edit.split(' ').collect();
    let f = match (w.get(1).copied().unwrap_or("default"), w[1].strip_prefix("env:")) {
        ("default", _) => FeatureName::Default,
        (_, Some(environment)) => FeatureName::environment(&environment.parse().unwrap()),
        (name, None) => name.into(),
    };
    macro_rules! done { ($e:expr) => { $e.map(|_| ()).map_err(|e| e.to_string()) }; }
    match w[0] {
        "rmfeature" => done!(m.remove_feature(&f)),
        "rmtask" => done!(m.remove_task(w[2].into(), None, &f)),
        "rmdep" => done!(m.remove_dependency(&w[2].parse().unwrap(), SpecType::Run, &[], &f)),
        "rmhost" => done!(m.remove_dependency(&w[2].parse().unwrap(), SpecType::Host, &[], &f)),
        "rmdepon" => {
            let platforms: Vec<_> = w[3..].iter().map(|p| p.parse().unwrap()).collect();
            done!(m.remove_dependency(&w[2].parse().unwrap(), SpecType::Run, &platforms, &f))
        }
        "rmpypi" => done!(m.remove_pypi_dependency(&w[2].parse().unwrap(), &[], &f)),
        "rmenv" => done!(m.remove_activation_env(vec![w[2].into()], None, &f)),
        "rmscript" => done!(m.remove_activation_scripts(vec![w[2].into()], None, &f)),
        "setenv" => done!(m.set_activation_env(vec![(w[2].into(), "1".into())], None, &f)),
        "addtask" => done!(m.add_task(w[2].into(), Task::Plain("echo".into()), None, &f)),
        "rmplat" => done!(m.remove_feature_platforms([w[2].parse().unwrap()].into_iter().collect(), &f)),
        "rmenvironment" => done!(m.remove_environment(w[1])),
        other => panic!("unknown edit {other}"),
    }
}

fn case(folder: &std::path::Path, name: &str, text: &str, edits: &str) -> String {
    std::fs::write(folder.join(name), text).unwrap();
    let mut before = match load(name, text) {
        Ok(before) => before.0,
        Err(error) => return format!("NOLOAD\u{1f}{error}\u{1f}"),
    };
    let provenance = ManifestProvenance::from_path(folder.join(name)).unwrap();
    let mut document = ManifestDocument::from_provenance(&provenance).unwrap();
    for edit in edits.split(';').filter(|edit| !edit.is_empty()) {
        let mut manifest = WorkspaceManifestMut { workspace: &mut before.value, document: &mut document };
        if let Err(error) = apply(&mut manifest, edit) {
            return format!("OPERR\u{1f}{edit}: {error}\u{1f}");
        }
    }
    let after = document.render().unwrap();
    match load(name, &after) {
        Err(error) => format!("BROKEN\u{1f}{after}\u{1f}{error}"),
        Ok((loaded, warnings)) => {
            let same = describe(&loaded, &[]) == describe(&before, &[]);
            format!("OK\u{1f}{after}\u{1f}{}\u{1f}{}", describe(&loaded, &warnings), if same { "" } else { "memory" })
        }
    }
}

#[test]
fn probe() {
    std::panic::set_hook(Box::new(|_| {}));
    let folder = std::env::temp_dir().join(format!("probe-{}", std::process::id()));
    std::fs::create_dir_all(&folder).unwrap();
    let mut out = String::new();
    for record in std::fs::read_to_string(std::env::var("PROBE_CASES").unwrap()).unwrap().split('\u{1e}') {
        let [id, name, text, edits] = record.split('\u{1f}').collect::<Vec<_>>()[..] else { continue };
        let result = std::panic::catch_unwind(|| case(&folder, name, text, edits)).unwrap_or("PANIC\u{1f}\u{1f}".into());
        out += &format!("{id}\u{1f}{result}\u{1e}");
    }
    std::fs::remove_dir_all(&folder).unwrap();
    std::fs::write(std::env::var("PROBE_OUT").unwrap(), out).unwrap();
}
