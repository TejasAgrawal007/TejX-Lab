use pixi_manifest::{AssociateProvenance, HasFeaturesIter, ManifestProvenance, Manifests};
use pixi_task_resolve::ManifestEnvironment;

fn chain(last: &str) -> String {
    let mut text = String::from(
        "[workspace]\nname = \"generated\"\nchannels = []\nplatforms = [\"linux-64\"]\n\n[feature]\n",
    );
    for number in 1..20000 {
        let next = number + 1;
        text += &::std::format!("f{number}.extends = [\"f{next}\"]\n");
    }
    text + &::std::format!("f20000.extends = [{last}]\n\n[environments]\ndev = [\"f1\"]\n")
}

#[test]
fn a_chain_of_20000_features_works() {
    let provenance = || ManifestProvenance::from_path("pixi.toml".into()).unwrap();
    let loaded = Manifests::from_workspace_source(chain("").with_provenance(provenance()));
    let workspace = loaded.unwrap_or_else(|_| ::std::panic!("the chain should load"));
    let name = "dev".parse().unwrap();
    let environment = ManifestEnvironment::named(&workspace.value.workspace, &name).unwrap();
    let features: Vec<_> = environment.features().map(|f| f.name.as_str()).collect();
    ::std::assert_eq!(features.len(), 20001);
    ::std::assert_eq!(features[..2], ["f1", "f2"]);
    ::std::assert_eq!(features[19999..], ["f20000", "default"]);
    let looped = chain("\"f1\"").with_provenance(provenance());
    ::std::assert!(Manifests::from_workspace_source(looped).is_err());
}
