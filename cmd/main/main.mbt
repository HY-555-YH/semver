///|
fn show_parse(text : String) -> @semver.Version {
  match @semver.Version::parse(text) {
    Ok(v) => {
      println("parse \{text} -> \{v.to_string()}")
      v
    }
    Err(e) => {
      println("parse \{text} -> error: \{e}")
      @semver.Version::new(0, 0, 0)
    }
  }
}

///|
fn main {
  println("== HY-555-YH/semver demo ==")
  let a = show_parse("1.2.3")
  let b = show_parse("1.3.0-alpha.1")
  let c = show_parse("2.0.0-rc.1+build.5")
  let _ = show_parse("01.2.3")
  println("")
  println("compare \{a.to_string()} vs \{b.to_string()} = \{a.compare(b)}")
  println("compare \{b.to_string()} vs \{c.to_string()} = \{b.compare(c)}")
  println("\{b.to_string()} is_prerelease = \{b.is_prerelease()}")
  println("")
  let v = show_parse("1.4.2")
  let ranges = [
    "^1.2.3", "~1.4.0", ">=2.0.0", "1.4.2", "*", ">=1.0.0 <2.0.0", "^1.0.0 || ^2.0.0",
    "^2.0.0 || ^3.0.0",
  ]
  for r in ranges {
    match v.satisfies(r) {
      Ok(ok) => println("\{v.to_string()} satisfies '\{r}' = \{ok}")
      Err(e) => println("range '\{r}' -> error: \{e}")
    }
  }
  println("")
  println("== sorting via the Compare trait ==")
  let versions = [
    @semver.Version::new(2, 0, 0),
    @semver.Version::new(1, 0, 0, prerelease=["rc", "1"]),
    @semver.Version::new(0, 9, 9),
    @semver.Version::new(1, 0, 0),
    @semver.Version::new(1, 0, 0, prerelease=["alpha"]),
  ]
  versions.sort()
  let sb = StringBuilder()
  for i = 0; i < versions.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string(versions[i].to_string())
  }
  println("sorted: \{sb.to_string()}")
  println("")
  println("== compiled Range, matched against several versions ==")
  match @semver.Range::parse("^1.2.3 || ~2.0.0") {
    Ok(range) => {
      println("range '^1.2.3 || ~2.0.0' compiled once")
      for text in ["1.5.0", "2.0.7", "2.1.0", "3.0.0"] {
        match @semver.Version::parse(text) {
          Ok(x) => println("  \{text} matches = \{range.matches(x)}")
          Err(_) => ()
        }
      }
    }
    Err(e) => println("range compile error: \{e}")
  }
  println("")
  println("== range algebra and explainable matching ==")
  match
    (
      @semver.Range::parse("^1.2.3"),
      @semver.Range::parse("~1.4.0"),
      @semver.Version::parse("1.0.0"),
    ) {
    (Ok(a), Ok(b), Ok(v)) => {
      println("^1.2.3 intersect ~1.4.0 = \{a.intersection(b).to_string()}")
      println("~1.4.0 subset of ^1.2.3 = \{b.is_subset_of(a)}")
      let ex = a.explain(v)
      for reason in ex.reasons {
        println("explain: \{reason}")
      }
      match ex.nearest {
        Some(n) => println("nearest accepted bound: \{n.to_string()}")
        None => ()
      }
    }
    _ => println("algebra demo setup failed")
  }
}
