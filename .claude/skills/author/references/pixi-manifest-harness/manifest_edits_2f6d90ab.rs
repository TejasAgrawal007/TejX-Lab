#![allow(clippy::disallowed_methods)]

use std::sync::atomic::{AtomicUsize, Ordering};

use pixi_manifest::{
    AssociateProvenance, FeatureName, ManifestDocument, ManifestProvenance, Manifests, SpecType,
    Task, WorkspaceManifestMut,
};

const PIXI: &str = r#"[workspace]
name = "groups"
channels = ["conda-forge", "bioconda"] # in this order
platforms = ["linux-64"]

# checks
[feature.lint.tasks]
lint = "ruff check"
fmt = "ruff format"

[feature.lint.dependencies]
ruff = "*" # any
typos = "*"

[feature.idle.activation.env]
IDLE = "1"

[feature.cuda]
channels = ["nvidia"]

[feature.cuda.activation.env]
A = "1"
B = "2" # both

[environments]
dev = ["cuda", "lint"]
gpu = { features = ["cuda"], solve-group = "all" }
"#;

const PYPROJECT: &str = r#"[project]
name = "groups"
version = "1.0"
dependencies = ["flask", "click"]

[project.optional-dependencies]
idle = ["black"]
test = ["pytest", "ruff"]

[dependency-groups]
docs = ["mkdocs"]
unused = ["sphinx"]

[tool.pixi.workspace]
channels = []
platforms = ["linux-64"]

[tool.pixi.environments]
dev = ["test", "docs"]
"#;

type Change = fn(&mut WorkspaceManifestMut<'_>);

fn lines(text: &str) -> Vec<String> {
    let lines = text.lines().map(|line| line.replace([' ', '\t'], ""));
    lines.filter(|line| !line.is_empty()).collect()
}

fn check(name: &str, text: &str, edits: &[(Change, &[(&str, &str)])]) {
    static RUN: AtomicUsize = AtomicUsize::new(0);
    for (change, differences) in edits {
        let run = RUN.fetch_add(1, Ordering::Relaxed);
        let folder = ::std::format!("edits-{}-{run}", std::process::id());
        let folder = std::env::temp_dir().join(folder);
        std::fs::create_dir_all(&folder).unwrap();
        std::fs::write(folder.join(name), text).unwrap();
        let provenance = || ManifestProvenance::from_path(folder.join(name)).unwrap();
        let mut document = ManifestDocument::from_provenance(&provenance()).unwrap();
        std::fs::remove_dir_all(&folder).unwrap();
        let load =
            |text: &str| Manifests::from_workspace_source(text.with_provenance(provenance()));
        let mut workspace = load(text).unwrap().value.workspace.value;
        change(&mut WorkspaceManifestMut {
            workspace: &mut workspace,
            document: &mut document,
        });
        let after = document.render().unwrap();
        ::std::assert!(load(&after).is_ok(), "{after}");
        let mut expected = text.to_string();
        for (before, behind) in *differences {
            ::std::assert_eq!(expected.matches(before).count(), 1, "{before}");
            expected = expected.replace(before, behind);
        }
        ::std::assert_eq!(lines(&after), lines(&expected));
    }
}

#[test]
fn deleting_a_feature_takes_it_out_of_the_environments() {
    let lint = "# checks\n[feature.lint.tasks]\nlint = \"ruff check\"\nfmt = \"ruff format\"\n\n[feature.lint.dependencies]\nruff = \"*\" # any\ntypos = \"*\"\n\n";
    let idle = "[feature.idle.activation.env]\nIDLE = \"1\"\n\n";
    let edits: [(Change, &[(&str, &str)]); 2] = [
        (
            |m| ::std::assert_eq!(m.remove_feature(&"lint".into()).unwrap().len(), 1),
            &[(lint, ""), ("[\"cuda\", \"lint\"]", "[\"cuda\"]")],
        ),
        (
            |m| ::std::assert!(m.remove_feature(&"idle".into()).unwrap().is_empty()),
            &[(idle, "")],
        ),
    ];
    check("pixi.toml", PIXI, &edits);
}

#[test]
fn deleting_one_entry_leaves_the_others() {
    let edits: [(Change, &[(&str, &str)]); 4] = [
        (
            |m| m.remove_task("fmt".into(), None, &"lint".into()).unwrap(),
            &[("fmt = \"ruff format\"\n", "")],
        ),
        (
            |m| {
                let typos = "typos".parse().unwrap();
                m.remove_dependency(&typos, SpecType::Run, &[], &"lint".into())
                    .unwrap();
            },
            &[("typos = \"*\"\n", "")],
        ),
        (
            |m| {
                let keys = ::std::vec!["A".to_string()];
                m.remove_activation_env(keys, None, &"cuda".into()).unwrap();
            },
            &[("A = \"1\"\n", "")],
        ),
        (
            |m| {
                let keys = ::std::vec!["IDLE".to_string()];
                m.remove_activation_env(keys, None, &"idle".into()).unwrap();
            },
            &[("[feature.idle.activation.env]\nIDLE = \"1\"\n", "")],
        ),
    ];
    check("pixi.toml", PIXI, &edits);
}

#[test]
fn deleting_requirements_of_a_pyproject() {
    fn remove(m: &mut WorkspaceManifestMut<'_>, requirement: &str, feature: FeatureName) {
        let requirement = requirement.parse().unwrap();
        m.remove_pypi_dependency(&requirement, &[], &feature)
            .unwrap();
    }
    let edits: [(Change, &[(&str, &str)]); 4] = [
        (
            |m| remove(m, "click", FeatureName::Default),
            &[(", \"click\"", "")],
        ),
        (|m| remove(m, "ruff", "test".into()), &[(", \"ruff\"", "")]),
        (
            |m| remove(m, "black", "idle".into()),
            &[("idle = [\"black\"]\n", "")],
        ),
        (
            |m| remove(m, "sphinx", "unused".into()),
            &[("unused = [\"sphinx\"]\n", "")],
        ),
    ];
    check("pyproject.toml", PYPROJECT, &edits);
}

#[test]
fn adding_entries_and_deleting_environments() {
    let edits: [(Change, &[(&str, &str)]); 3] = [
        (
            |m| {
                let task = Task::Plain("ty check".into());
                m.add_task("types".into(), task, None, &"lint".into())
                    .unwrap();
            },
            &[(
                "fmt = \"ruff format\"\n",
                "fmt = \"ruff format\"\ntypes = \"ty check\"\n",
            )],
        ),
        (
            |m| {
                let variables = ::std::vec![("C".to_string(), "3".to_string())];
                m.set_activation_env(variables, None, &"cuda".into())
                    .unwrap();
            },
            &[("B = \"2\" # both\n", "B = \"2\" # both\nC = \"3\"\n")],
        ),
        (
            |m| ::std::assert!(m.remove_environment("dev").unwrap()),
            &[("dev = [\"cuda\", \"lint\"]\n", "")],
        ),
    ];
    check("pixi.toml", PIXI, &edits);
}
