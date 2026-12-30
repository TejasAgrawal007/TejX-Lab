package input_by_name_7b3e19c4_test

import (
	"bytes"
	"compress/gzip"
	"context"
	"encoding/base64"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

var bin, buildFailure string

func TestMain(m *testing.M) {
	bin, _ = os.MkdirTemp("", "mlr")
	out, err := exec.Command("go", "build", "-o", bin+"/mlr", "github.com/johnkerl/miller/v6/cmd/mlr").CombinedOutput()
	if err != nil {
		buildFailure = fmt.Sprintf("mlr does not build: %v\n%s", err, out)
	}
	code := m.Run()
	os.RemoveAll(bin)
	os.Exit(code)
}

type files map[string]string

type row struct{ command, want string }

func newlines(text string) string { return strings.ReplaceAll(text, `\n`, "\n") }

func check(t *testing.T, given files, rows ...row) {
	t.Helper()
	if buildFailure != "" {
		t.Fatal(buildFailure)
	}
	for _, r := range rows {
		dir := t.TempDir()
		for name, text := range given {
			path := filepath.Join(dir, name)
			os.MkdirAll(filepath.Dir(path), 0o755)
			if err := os.WriteFile(path, []byte(newlines(text)), 0o644); err != nil {
				t.Fatal(err)
			}
		}
		ctx, cancel := context.WithTimeout(context.Background(), time.Minute)
		c := exec.CommandContext(ctx, "/bin/sh", "-c", r.command)
		c.Dir, c.Env = dir, []string{"HOME=" + dir, "PATH=" + bin + ":/usr/bin:/bin", "TZ=UTC"}
		out, err := c.CombinedOutput()
		cancel()
		if err != nil || string(out) != newlines(r.want) {
			t.Errorf("%s (%v)\ngot:\n%s\nwant:\n%s", r.command, err, out, newlines(r.want))
		}
	}
}

func gz(text string) string {
	var buffer bytes.Buffer
	w := gzip.NewWriter(&buffer)
	w.Write([]byte(newlines(text)))
	w.Close()
	return buffer.String()
}

func packed(text string) string {
	data, _ := base64.StdEncoding.DecodeString(text)
	return string(data)
}

var formats = files{
	"f.csv":    `a,b\n1,"x,y"\n`,
	"f.tsv":    "a\tb\n1\tx,y\n",
	"f.json":   `[{"a": 1, "b": "x,y"}]\n`,
	"f.jsonl":  `{"a": 1, "b": "x,y"}\n`,
	"f.ndjson": `{"a": 1, "b": "x,y"}\n`,
	"f.yaml":   `- a: 1\n  b: x,y\n`,
	"f.yml":    `a: 1\nb: x,y\n`,
	"f.xtab":   `a   1\nb   x,y\n`,
	"f.nidx":   `1   x,y\n`,
	"f.dkvp":   `a=1,b=x\n`,
	"f.pprint": `a   b\n1   x,y\n`,
}

func TestEachEndingIsReadInItsFormat(t *testing.T) {
	for _, ending := range []string{"csv", "tsv", "json", "jsonl", "ndjson", "yaml", "yml", "xtab", "pprint"} {
		check(t, formats, row{`mlr --iauto --ojsonl cat f.` + ending, `{"a": 1, "b": "x,y"}\n`})
	}
	check(t, formats, row{`mlr --iauto --ojsonl cat f.nidx f.dkvp`, `{"1": 1, "2": "x,y"}\n{"a": 1, "b": "x"}\n`})
}

func TestDashIAutoIsTheSameFlag(t *testing.T) {
	check(t, formats, row{`mlr -i auto --ojsonl cat f.tsv f.nidx`, `{"a": 1, "b": "x,y"}\n{"1": 1, "2": "x,y"}\n`})
}

func TestEndingsInUpperOrLowerCase(t *testing.T) {
	check(t, files{"A.CSV": `a\n1\n`, "B.JSON": `{"a": 2}`, "C.YML": `a: 3\n`, "d.CSV.gz": gz(`a\n4\n`)},
		row{`mlr --iauto cat A.CSV B.JSON C.YML d.CSV.gz`, `a=1\na=2\na=3\na=4\n`})
}

func TestCompressedFiles(t *testing.T) {
	check(t, files{
		"a.csv.gz":   gz(`a,b\n1,2\n`),
		"b.json.bz2": packed("QlpoOTFBWSZTWUZJ2lQAAAbbgAAQUAQMEAAKMAAACiAAIaTRiejQgGgD/qBvKPAQU4S0XckU4UJBGSdpUA=="),
		"c.tsv.zst":  packed("KLUv/QQAQQAAYQliCjUJNgo9OAPi"),
		"d.txt.gz":   gz(`a=7,b=8\n`),
	}, row{`mlr --iauto cat a.csv.gz b.json.bz2 c.tsv.zst d.txt.gz`, `a=1,b=2\na=3,b=4\na=5,b=6\na=7,b=8\n`})
}

func TestOtherNamesAreReadAsWithoutAFlag(t *testing.T) {
	check(t, files{"notes.txt": `a=1\n`, "csv": `b,c\n`, "old.csv.bak": `a=3\n`, "x.json/plain": `a=4\n`, "x.csv.d/y.json": `{"a": 5}`, "u.csv": `a=6\n`,
		"a.csv.GZ": `a=7\n`, "a.csv.z": packed("eJxLtLXgAgACuQDh"), "notes.md": `a=9\n`},
		row{`mlr --iauto --ojsonl cat notes.txt csv old.csv.bak x.json/plain x.csv.d/y.json`, `{"a": 1}\n{"1": "b", "2": "c"}\n{"a": 3}\n{"a": 4}\n{"a": 5}\n`},
		row{`mlr --iauto cat a.csv.GZ a.csv.z notes.md`, `a=7\na=8\na=9\n`},
		row{`mlr --iauto --ojsonl cat "file://$PWD/u.csv"`, `{"a": 6}\n`})
}

func TestReplAndScriptRejectTheFlag(t *testing.T) {
	for _, flag := range []string{"--iauto", "-i auto"} {
		check(t, formats, row{`mlr ` + flag + ` cat f.csv; for c in repl "script -e true"; do for f in "$c ` + flag + `" "` + flag + ` $c"; do mlr $f f.csv < f.dkvp > out 2>&1 || echo no; done; done`, `a=1,b=x,y\nno\nno\nno\nno\n`})
	}
}

func TestStandardInputIsReadAsWithoutAFlag(t *testing.T) {
	check(t, nil, row{`echo a=1,b.c=2 | mlr --iauto --ojsonl put '$f = FILENAME'`, `{"a": 1, "b": {"c": 2}, "f": "(stdin)"}\n`},
		row{`echo a=1 | mlr --iauto -n put 'end {print NR}'`, `0\n`})
}

func TestCountersGoOnFromFileToFile(t *testing.T) {
	check(t, files{"a.csv": `a\n1\n2\n`, "none.csv": `a\n`, "b.jsonl": `{"a": 3}\n{"a": 4}\n`, "c.csv": `a\n5\n`, "d.nidx": `6\n`},
		row{`mlr --iauto put -q 'print NR." ".FNR." ".FILENUM." ".FILENAME; end {print NR." ".FILENUM}' a.csv none.csv b.jsonl c.csv d.nidx`,
			`1 1 1 a.csv\n2 2 1 a.csv\n3 1 3 b.jsonl\n4 2 3 b.jsonl\n5 1 4 c.csv\n6 1 5 d.nidx\n6 5\n`})
}

func TestLongFilesOfDifferentFormats(t *testing.T) {
	given := files{"a.csv": `i\n`}
	for i := 1; i <= 1200; i++ {
		given["a.csv"] += fmt.Sprintln(i)
		given["b.json"] += fmt.Sprintf("{\"i\": %d}\n", i)
		given["c.dkvp"] += fmt.Sprintf("i=%d\n", i)
	}
	check(t, given,
		row{`mlr --iauto filter 'NR % 1000 == 0' then put '$n = NR; $f = FILENAME' a.csv b.json c.dkvp`, `i=1000,n=1000,f=a.csv\ni=800,n=2000,f=b.json\ni=600,n=3000,f=c.dkvp\n`},
		row{`mlr --iauto head -n 2 a.csv b.json c.dkvp`, `i=1\ni=2\n`})
}

func TestGivenFieldSeparatorIsUsedForAllFiles(t *testing.T) {
	check(t, files{"a.csv": `a;b\n1,5;2\n`, "b.dkvp": `a=3,5;b=4\n`, "c.nidx": `5 6;7\n`, "d.json": `{"a": "8;9"}`, "e.txt": `a=0;b=1\n`, "f.dkvp": `a=1;;b:2,c==3\n`},
		row{`mlr --iauto --ojsonl --ifs ';' cat a.csv b.dkvp c.nidx d.json e.txt`,
			`{"a": "1,5", "b": 2}\n{"a": "3,5", "b": 4}\n{"1": "5 6", "2": 7}\n{"a": "8;9"}\n{"a": 0, "b": 1}\n`},
		row{`mlr --iauto --ojsonl --ifs-regex '[;,]+' --ips-regex '[:=]+' cat f.dkvp`, `{"a": 1, "b": 2, "c": 3}\n`},
		row{`mlr --ifs semicolon --iauto --oxtab cat a.csv`, `a 1,5\nb 2\n`})
}

func TestGivenPairAndRecordSeparatorsAreUsedForAllFiles(t *testing.T) {
	check(t, files{"a.dkvp": `a:1,b:2\n`, "b.xtab": `a:3\nb:4\n`, "c.csv": `a,b\n5,6\n`, "d.dkvp": "a=1|a=2|", "e.nidx": "7 8|9 10|"},
		row{`mlr --iauto --ips : cat a.dkvp b.xtab c.csv`, `a=1,b=2\na=3,b=4\na=5,b=6\n`},
		row{`mlr --iauto --irs '|' cat d.dkvp e.nidx`, `a=1\na=2\n1=7,2=8\n1=9,2=10\n`})
}

func TestSeparatorVariablesFollowTheFile(t *testing.T) {
	check(t, files{"a.csv": `a\n1\n`, "b.nidx": `2\n`, "c.xtab": `a 3\n`, "d.dkvp": `a=4\n`, "e.json": `{"a": 5}`, "f.dkvp": `a:6;b:7|`},
		row{`mlr --iauto put -q 'print FILENAME . (IRS == "N/A")' a.csv e.json d.dkvp`, `a.csvfalse\ne.jsontrue\nd.dkvpfalse\n`},
		row{`mlr --idkvp --ifs ';' --ips : --irs '|' --ojsonl put '$s = IFS . IPS . IRS' f.dkvp`, `{"a": 6, "b": 7, "s": ";:|"}\n`},
		row{`mlr --iauto --ojsonl put '$s = IPS' a.csv b.nidx c.xtab d.dkvp`, `{"a": 1, "s": "N/A"}\n{"1": 2, "s": "N/A"}\n{"a": 3, "s": " "}\n{"a": 4, "s": "="}\n`},
		row{`mlr --iauto --ojsonl put '$s = IFS' a.csv b.nidx d.dkvp`, `{"a": 1, "s": ","}\n{"1": 2, "s": " "}\n{"a": 4, "s": ","}\n`},
		row{`mlr --iauto --ojsonl rank -f a then put '$s = IFS' a.csv b.nidx`, `{"a": 1, "a_rank": 1, "s": ","}\n{"1": 2, "s": " "}\n`},
		row{`mlr --iauto --ojsonl --ifs ';' put '$s = IFS' a.csv d.dkvp`, `{"a": 1, "s": ";"}\n{"a": 4, "s": ";"}\n`})
}

func TestLastInputFormatFlagWins(t *testing.T) {
	check(t, files{"a.tsv": `a,b\n1,2\n`, "b.csv": `a,b\n3,4\n`},
		row{`mlr --iauto --icsv --ojsonl cat a.tsv b.csv`, `{"a": 1, "b": 2}\n{"a": 3, "b": 4}\n`},
		row{`mlr --ijson --iauto --ojsonl cat b.csv`, `{"a": 3, "b": 4}\n`},
		row{`mlr --pprint --iauto cat b.csv`, `a b\n3 4\n`},
		row{`mlr --iusv --iauto cat b.csv`, `a=3,b=4\n`},
		row{`mlr --iauto --c2l cat a.tsv`, `{"a": 1, "b": 2}\n`},
		row{`mlr --c2l --iauto cat a.tsv`, `{"a,b": "1,2"}\n`})
}

func TestFlagInMlrrc(t *testing.T) {
	check(t, files{"a.tsv": `a,b\n1,2\n`, "b.json": `{"a": 3}`, ".mlrrc": `iauto\nojsonl\n`},
		row{`mlr cat a.tsv b.json`, `{"a,b": "1,2"}\n{"a": 3}\n`},
		row{`mlr --icsv cat a.tsv`, `{"a": 1, "b": 2}\n`})
	check(t, files{"b.json": `{"a": 3}`, ".mlrrc": `icsv\nojsonl\n`}, row{`mlr --iauto cat b.json`, `{"a": 3}\n`})
}

func TestReaderFlagsReachEveryFormat(t *testing.T) {
	check(t, files{"a.csv": `#x\n1,2\n3\n`, "b.tsv": "4\t5\n#y\n", "c.dkvp": `#z\na=6\n`},
		row{`mlr --iauto --ojsonl --skip-comments --implicit-csv-header --allow-ragged-csv-input cat a.csv b.tsv c.dkvp`,
			`{"1": 1, "2": 2}\n{"1": 3}\n{"1": 4, "2": 5}\n{"a": 6}\n`})
}

func TestBlankCsvLinesWithSkipTrivialRecords(t *testing.T) {
	check(t, files{"a.csv": `a,b\n1,2\n\n,\n`, "b.json": `[{"a": 3}, {}]`}, row{`mlr --iauto skip-trivial-records a.csv b.json`, `a=1,b=2\na=3\n`})
}

var dotted = files{
	"a.csv":     `id,x.y\n1,2\n`,
	"b.json":    `[{"id": 3, "x.y": 4}]`,
	"c.tsv":     "id\tx.y\n5\t6\n",
	"d.jsonl":   `{"id": 7, "x.y": 8}\n`,
	"e.yaml":    `id: 9\nx.y: 10\n`,
	"f.txt":     `id=11,x.y=12\n`,
	"g.csv.gz":  gz(`id,x.y\n13,14\n`),
	"h.json.gz": gz(`{"id": 15, "x.y": 16}`),
}

func TestJsonOutputOfDottedNamesFromSeveralFormats(t *testing.T) {
	check(t, dotted,
		row{`mlr --iauto --ojson cat a.csv b.json`, `[\n{\n  "id": 1,\n  "x": {\n    "y": 2\n  }\n},\n{\n  "id": 3,\n  "x.y": 4\n}\n]\n`},
		row{`mlr --iauto --ojsonl cat b.json c.tsv d.jsonl e.yaml f.txt`, `{"id": 3, "x.y": 4}\n{"id": 5, "x": {"y": 6}}\n{"id": 7, "x.y": 8}\n{"id": 9, "x.y": 10}\n{"id": 11, "x": {"y": 12}}\n`},
		row{`mlr --iauto --ojsonl cat g.csv.gz h.json.gz`, `{"id": 13, "x": {"y": 14}}\n{"id": 15, "x.y": 16}\n`},
		row{`mlr --iauto --oyaml cat b.json a.csv`, `- id: 3\n  x.y: 4\n- id: 1\n  x:\n    "y": 2\n`})
}

func TestJsonOutputOfDottedNamesAfterVerbs(t *testing.T) {
	check(t, dotted, row{`mlr --iauto --ojsonl put '${x.y} += 1; ${p.q} = FILENUM' then cut -o -f id,x.y,p.q then head -n 2 a.csv b.json c.tsv`,
		`{"id": 1, "x": {"y": 3}, "p": {"q": 1}}\n{"id": 3, "x.y": 5, "p.q": 2}\n`})
}

func TestJsonOutputOfDottedNamesAfterVerbsWritingAtTheEnd(t *testing.T) {
	check(t, dotted,
		row{`mlr --iauto --ojsonl rank -f id a.csv b.json`, `{"id": 1, "x": {"y": 2}, "id_rank": 1}\n{"id": 3, "x.y": 4, "id_rank": 2}\n`},
		row{`mlr --iauto --ojsonl fraction -f id b.json a.csv`, `{"id": 3, "x.y": 4, "id_fraction": 0.75}\n{"id": 1, "x": {"y": 2}, "id_fraction": 0.25}\n`},
		row{`mlr --iauto --ojsonl put '$v = "p"' then nest --implode --values --across-records -f v --nested-fs ';' a.csv b.json`, `{"id": 1, "x": {"y": 2}, "v": "p"}\n{"id": 3, "x.y": 4, "v": "p"}\n`},
		row{`mlr --iauto --ojsonl put '$k = "n"' then reshape -s k,id a.csv b.json`, `{"x": {"y": 2}, "n": 1}\n{"x.y": 4, "n": 3}\n`})
}

func TestCountersAfterVerbsWritingAtTheEnd(t *testing.T) {
	for _, verb := range []string{`rank -f id`, `fraction -f id`, `nest --implode --values --across-records -f x.y --nested-fs ';'`, `reshape -s id,x.y`} {
		check(t, dotted, row{`for f in --icsv --iauto; do mlr $f ` + verb + ` then put -q 'print NR.FILENUM.FILENAME' a.csv g.csv.gz | uniq; done`, `22g.csv.gz\n22g.csv.gz\n`})
	}
}

func TestFlattenFlagsWithSeveralFormats(t *testing.T) {
	check(t, files{"a.csv": `x.y,p:q\n2,3\n`, "b.json": `{"x.y": 4, "p:q": 5, "m": {"n": 6}}`},
		row{`mlr --iauto --ojsonl --no-auto-unflatten cat a.csv b.json`, `{"x.y": 2, "p:q": 3}\n{"x.y": 4, "p:q": 5, "m": {"n": 6}}\n`},
		row{`mlr --iauto --ojsonl --flatsep : cat a.csv b.json`, `{"x.y": 2, "p": {"q": 3}}\n{"x.y": 4, "p:q": 5, "m": {"n": 6}}\n`},
		row{`mlr --iauto --ojsonl flatten a.csv b.json`, `{"x.y": 2, "p:q": 3}\n{"x.y": 4, "p:q": 5, "m.n": 6}\n`},
		row{`mlr --iauto cat a.csv b.json`, `x.y=2,p:q=3\nx.y=4,p:q=5,m.n=6\n`})
}

func TestFilesOfOneFormatGiveWhatItsFlagGives(t *testing.T) {
	check(t, dotted,
		row{`mlr --iauto --ojsonl count-distinct -f x.y a.csv g.csv.gz`, `{"x": {"y": 2}, "count": 1}\n{"x": {"y": 14}, "count": 1}\n`},
		row{`mlr --iauto --ojsonl count-distinct -f x.y b.json h.json.gz`, `{"x.y": 4, "count": 1}\n{"x.y": 16, "count": 1}\n`},
		row{`mlr --iauto --ojson filter false b.json`, `[\n]\n`},
		row{`echo '[{' > bad.json; for i in 1 2 3; do mlr --iauto cat b.json bad.json a.csv > out 2>&1 || { echo failed; break; }; done`, `failed\n`})
}

func joinByName(t *testing.T, flag string) {
	given := files{
		"l.csv": `id,l\n1,a\n2,b\n4,d\n`, "l.json": `[{"id": 1, "l": "a"}, {"id": 2, "l": "b"}, {"id": 4, "l": "d"}]`,
		"l.TSV.gz": gz("id\tl\n1\ta\n2\tb\n4\td\n"), "l.txt": `id=1,l=a\nid=2,l=b\nid=4,l=d\n`, "l.dat": `id;l\n1;a\n2;b\n4;d\n`, "s.csv": `id;l\n1;a\n2;b\n4;d\n`, "r.dkvp": `id=1;r=x\nid=2;r=y\n`,
		"r.csv": `id,r\n1,x\n2,y\n3,z\n`, "r.dat": `id,r\n1,x\n2,y\n3,z\n`, "r.json": `[{"id": 1, "r": "x"}, {"id": 2, "r": "y"}, {"id": 3, "r": "z"}]`, "r.nidx": `1 x\n2 y\n3 z\n`, "r.pprint": `id   r\n1    x\n2    y\n`,
	}
	pairs := `id=1,l=a,r=x\nid=2,l=b,r=y\n`
	check(t, given,
		row{`mlr --iauto join ` + flag + ` -j id -f l.json r.csv`, pairs},
		row{`mlr --iauto join ` + flag + ` -j id -f l.csv r.json`, pairs},
		row{`mlr --iauto join ` + flag + ` -j id -f l.TSV.gz r.csv`, pairs},
		row{`mlr --iauto join ` + flag + ` -j id -f l.txt r.json`, pairs},
		row{`mlr --iauto join ` + flag + ` -j id -r 1 -f l.csv r.nidx`, `id=1,l=a,2=x\nid=2,l=b,2=y\n`},
		row{`mlr --iauto join ` + flag + ` --icsv --ifs ';' -j id -f l.dat r.json`, pairs},
		row{`mlr --iauto join ` + flag + ` --ifs ';' -j id -f s.csv r.csv`, pairs},
		row{`mlr --ipprint join ` + flag + ` -i auto -j id -f l.csv r.pprint`, pairs},
		row{`mlr --iauto --ifs ';' join ` + flag + ` -j id -f s.csv r.dkvp`, pairs},
		row{`mlr --icsv join ` + flag + ` -i auto -j id -f l.json r.dat`, pairs},
		row{`mlr --ijson join ` + flag + ` --iauto -j id -f l.txt r.json`, pairs})
	check(t, dotted,
		row{`mlr --iauto --ojsonl join ` + flag + ` -j id -f a.csv then put '$z = 1' a.csv`, `{"id": 1, "x": {"y": 2}, "z": 1}\n`},
		row{`mlr --iauto --ojsonl join ` + flag + ` -j id -f b.json then put '$z = 1' b.json`, `{"id": 3, "x.y": 4, "z": 1}\n`})
}

func TestJoinReadsTheLeftFileByItsName(t *testing.T) { joinByName(t, "-u") }

func TestSortedJoinReadsTheLeftFileByItsName(t *testing.T) { joinByName(t, "-s") }

func TestInPlaceKeepsEachFormat(t *testing.T) {
	check(t, formats, row{`mlr -I --iauto put '$c = FNR' f.* && cat f.csv f.dkvp f.json f.jsonl f.ndjson f.nidx f.pprint f.tsv f.xtab f.yaml f.yml`,
		`a,b,c\n1,"x,y",1\n` + `a=1,b=x,c=1\n` + `[\n{\n  "a": 1,\n  "b": "x,y",\n  "c": 1\n}\n]\n` + strings.Repeat(`{"a": 1, "b": "x,y", "c": 1}\n`, 2) +
			`1 x,y 1\n` + `a b   c\n1 x,y 1\n` + "a\tb\tc\n1\tx,y\t1\n" + `a 1\nb x,y\nc 1\n` + strings.Repeat(`- a: 1\n  b: x,y\n  c: 1\n`, 2)})
}

func TestInPlaceWithOtherNames(t *testing.T) {
	check(t, files{"notes.txt": `a=1\n`, "B.CSV": `a\n2\n`}, row{`mlr -I -i auto put '$c = FILENAME' notes.txt B.CSV && cat notes.txt B.CSV`, `a=1,c=notes.txt\na,c\n2,B.CSV\n`})
}

func TestInPlaceWithAnOutputFormat(t *testing.T) {
	check(t, files{"p.csv": `a,x.y\n1,2\n`, "q.jsonl": `{"a": 3, "x.y": 4}\n`},
		row{`mlr -I --iauto --ojsonl cat p.csv q.jsonl && cat p.csv q.jsonl`, `{"a": 1, "x": {"y": 2}}\n{"a": 3, "x.y": 4}\n`},
		row{`mlr -I --iauto --odkvp cat p.csv q.jsonl && cat p.csv q.jsonl`, `a=1,x.y=2\na=3,x.y=4\n`},
		row{`mlr -I --c2p --iauto cat p.csv q.jsonl && cat p.csv q.jsonl`, `a x.y\n1 2\na x.y\n3 4\n`},
		row{`mlr -I --iauto -o xtab cat p.csv q.jsonl && cat p.csv q.jsonl`, `a   1\nx.y 2\na   3\nx.y 4\n`})
}

func TestInPlaceWithNestedValuesAndSeparators(t *testing.T) {
	check(t, files{"p.csv": `a,x.y\n1,2\n`, "q.jsonl": `{"a": 3, "x.y": 4}\n`, "r.csv": `a;b\n1;2\n`, "s.dkvp": `a=3;b=4\n`},
		row{`mlr -I --iauto put '$m = {"n": $a}' p.csv q.jsonl && cat p.csv q.jsonl`, `a,x.y,m.n\n1,2,1\n{"a": 3, "x.y": 4, "m": {"n": 3}}\n`},
		row{`mlr -I --iauto --fs ';' put '$c = $a . $b' r.csv s.dkvp && cat r.csv s.dkvp`, `a;b;c\n1;2;12\na=3;b=4;c=34\n`})
}

func TestOutputFormatIsNotGuessed(t *testing.T) {
	check(t, dotted, row{`mlr --iauto cat a.csv b.json && mlr -I --icsv put '$z = 1' a.csv && cat a.csv`, `id=1,x.y=2\nid=3,x.y=4\nid=1,x.y=2,z=1\n`})
}

func TestFlagIsInTheHelp(t *testing.T) {
	check(t, nil, row{`mlr help file-format-flags | grep -oE -e '^--(iauto|icsv) ' | sort`, `--iauto \n--icsv \n`})
}
