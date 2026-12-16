///|
let usage : String =
  #|moon run cmd/main -- <command> [options]
  #|  intersect <r1> <r2> [more ranges]
  #|  diff <old> <new>
  #|  equiv <r1> <r2>
  #|  conflict <label=range> [more constraints]
  #|  explain <version> <range>
  #|  help, --help
  #|
  #|--syntax <npm|cargo|ruby|strict>   default grammar (npm)
  #|--syntax1 <grammar>               first range in a multi-range command
  #|--syntax2 <grammar>               second range in a multi-range command
  #|--policy <same-tuple|always|never>
  #|Run without arguments for examples.

///|
fn[T] die(message : String) -> T {
  eprintln("semver: " + message)
  abort("")
}

///|
priv struct Options {
  syntax : @moonsver.Syntax
  syntax1 : @moonsver.Syntax?
  syntax2 : @moonsver.Syntax?
  policy : @moonsver.PrereleasePolicy?
  args : Array[String]
}

///|
fn grammar(name : String) -> @moonsver.Syntax {
  match name {
    "npm" => @moonsver.Syntax::npm()
    "cargo" => @moonsver.Syntax::cargo()
    "ruby" => @moonsver.Syntax::ruby()
    "strict" => @moonsver.Syntax::strict()
    _ => die("unknown syntax '\{name}' (expected npm, cargo, ruby or strict)")
  }
}

///|
fn option_value(argv : Array[String], i : Int32) -> String {
  if i + 1 >= argv.length() || argv[i + 1].has_prefix("--") {
    die("expected a value for \{argv[i]}")
  }
  argv[i + 1]
}

///|
fn parse_options(argv : Array[String]) -> Options {
  let mut syntax = @moonsver.Syntax::npm()
  let mut syntax1 = None
  let mut syntax2 = None
  let mut policy = None
  let args = []
  let flags = []
  let mut i = 0
  while i < argv.length() {
    let arg = argv[i]
    if !arg.has_prefix("--") {
      args.push(arg)
      i += 1
      continue
    }
    if arg == "--help" {
      return { syntax, syntax1, syntax2, policy, args: ["help"], }
    }
    if flags.contains(arg) {
      die("duplicate option \{arg}")
    }
    match arg {
      "--syntax" => syntax = grammar(option_value(argv, i))
      "--syntax1" => syntax1 = Some(grammar(option_value(argv, i)))
      "--syntax2" => syntax2 = Some(grammar(option_value(argv, i)))
      "--policy" => {
        let value = option_value(argv, i)
        policy = Some(
          match value {
            "same-tuple" => @moonsver.SameTuple
            "always" => Always
            "never" => Never
            _ =>
              die(
                "unknown policy '\{value}' (expected same-tuple, always or never)",
              )
          },
        )
      }
      _ => die("unknown option \{arg}")
    }
    flags.push(arg)
    i += 2
  }
  if args.is_empty() {
    die("expected a command, see help")
  }
  if (syntax1 is Some(_) || syntax2 is Some(_)) &&
    (args.length() < 3 || args[0] == "explain") {
    die("--syntax1 and --syntax2 require at least two ranges")
  }
  if args[0] == "help" && !flags.is_empty() {
    die("help takes no options")
  }
  { syntax, syntax1, syntax2, policy, args, }
}

///|
fn Options::parse_range(
  self : Options,
  text : String,
  index : Int32,
) -> @moonsver.Range {
  let syntax = match index {
    0 => self.syntax1.unwrap_or(self.syntax)
    1 => self.syntax2.unwrap_or(self.syntax)
    _ => self.syntax
  }
  @moonsver.Range::parse(text, syntax~) catch {
    e => die("invalid range '\{text}' — \{e}")
  }
}

///|
fn Options::compile(
  self : Options,
  range : @moonsver.Range,
) -> @semver.VersionSet {
  @semver.VersionSet::from_range_with(
    range,
    self.policy.unwrap_or(range.policy()),
  )
}

///|
fn example(v : @moonsver.Version?) -> String {
  v.map(x => x.to_string()).unwrap_or("None")
}

///|
fn conflict(opts : Options) -> Unit {
  if opts.args.length() < 2 {
    die("conflict expects at least one label=range")
  }
  let constraints = []
  for i, arg in opts.args[1:] {
    guard arg.split_once("=") is Some((label, text)) else {
      die("expected label=range, got '\{arg}'")
    }
    if label.trim().is_empty() || text.trim().is_empty() {
      die("expected a non-empty label and range in '\{arg}'")
    }
    let range = opts.parse_range(text.to_owned(), i)
    constraints.push(@semver.NamedConstraint::{
      label: label.to_owned(),
      range,
      set: opts.compile(range),
    })
  }
  match @semver.analyze_constraints(constraints) {
    Satisfiable(combined~, min_version~) => {
      println("satisfiable = \{combined}")
      println("min_version = \{min_version}")
    }
    Unsatisfiable(minimal_core~) => {
      let labels = minimal_core.map(c => c.label).join(", ")
      println("minimal_core = [\{labels}]")
    }
  }
}

///|
fn run(argv : Array[String]) -> Unit {
  let opts = parse_options(argv)
  let args = opts.args
  match args[0] {
    "help" => {
      if args.length() != 1 {
        die("help takes no arguments")
      }
      println(usage)
    }
    "intersect" => {
      if args.length() < 3 {
        die("intersect expects at least two ranges")
      }
      let mut set = @semver.VersionSet::universal()
      for i, text in args[1:] {
        set = set.intersection(opts.compile(opts.parse_range(text, i)))
      }
      println("intersection = \{set}")
      println("min_version = \{example(set.min_version())}")
    }
    "diff" | "equiv" => {
      if args.length() != 3 {
        die("\{args[0]} expects two ranges")
      }
      let a = opts.compile(opts.parse_range(args[1], 0))
      let b = opts.compile(opts.parse_range(args[2], 1))
      if args[0] == "equiv" {
        println(a.is_equivalent_to(b))
      } else {
        let d = @semver.diff_sets(a, b)
        println("kind = \{d.kind}")
        println("added_example = \{example(d.added_example)}")
        println("removed_example = \{example(d.removed_example)}")
        println("overlap_example = \{example(d.overlap_example)}")
      }
    }
    "conflict" => conflict(opts)
    "explain" => {
      if args.length() != 3 {
        die("explain expects a version and a range")
      }
      let version = @moonsver.Version::parse(args[1], syntax=opts.syntax) catch {
        e => die("invalid version '\{args[1]}' — \{e}")
      }
      let range = opts.parse_range(args[2], 0)
      let policy = opts.policy
      println(@semver.explain(range, version, policy?))
    }
    _ => die("unknown command '\{args[0]}', see help")
  }
}

///|
fn main {
  let argv = @env.args()
  if argv.length() > 1 {
    run(argv[1:].to_owned())
    return
  }
  println("Cargo 1.2.3 vs npm ^1.2.3")
  run(["equiv", "--syntax1", "cargo", "1.2.3", "--syntax2", "npm", "^1.2.3"])
  println("Ruby ~> 1.2 to npm ~1.2")
  run(["diff", "--syntax1", "ruby", "~> 1.2", "--syntax2", "npm", "~1.2"])
  println("Conflicting requirements")
  run([
    "conflict", "app=^1.0.0", "lib-a=>=1.5.0", "lib-b=<1.4.0", "lib-c=>=1.0.0",
  ])
  println("Prerelease policy")
  run(["explain", "1.5.0-beta", "^1.2.3"])
  println("Gap between two branches")
  run(["explain", "2.0.1", ">=1.0.0 <=2.0.0 || >=10.0.0"])
}
