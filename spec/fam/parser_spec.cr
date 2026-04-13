require "../spec_helper"

describe Quartz::FAM::Parser do
  it "parses a minimal App() manifest" do
    src = <<-FAM
      App(
          appid="hello_world",
          name="Hello World",
          apptype=FlipperAppType.EXTERNAL,
          entry_point="hello_world_app",
          requires=["gui"],
          stack_size=1 * 1024,
          order=10,
      )
      FAM

    entries = Quartz::FAM::Parser.parse(src)
    entries.size.should eq 1
    e = entries.first
    e.kind.should eq "App"
    e.appid.should eq "hello_world"
    e.name.should eq "Hello World"
    e.apptype.should eq "EXTERNAL"
    e.entry_point.should eq "hello_world_app"
    e.requires.should eq ["gui"]
    e.order.should eq 10
  end

  it "parses multiple App and ExtApp entries" do
    src = <<-FAM
      # a comment
      App(
          appid="core",
          name="Core",
          apptype=FlipperAppType.SERVICE,
          sources=["*.c", "helpers/*.c"],
      )

      ExtApp(
          appid="myplug",
          name='MyPlug',
          apptype=FlipperAppType.PLUGIN,
          entry_point="myplug_ep",
          requires=["core"],
          icon="A_MyPlug_10x10",
      )
      FAM

    entries = Quartz::FAM::Parser.parse(src)
    entries.size.should eq 2

    core = entries[0]
    core.kind.should eq "App"
    core.appid.should eq "core"
    core.apptype.should eq "SERVICE"
    core.sources.should eq ["*.c", "helpers/*.c"]

    plug = entries[1]
    plug.kind.should eq "ExtApp"
    plug.name.should eq "MyPlug"
    plug.apptype.should eq "PLUGIN"
    plug.requires.should eq ["core"]
    plug.icon.should eq "A_MyPlug_10x10"
  end

  it "raises ParseError with line/column on unterminated call" do
    src = "# header\nApp(\n    appid=\"oops\","
    exc = expect_raises(Quartz::FAM::ParseError) do
      Quartz::FAM::Parser.parse(src)
    end
    exc.line.should eq 2
    exc.column.should eq 1
    exc.message.not_nil!.should contain "line 2"
  end

  it "ignores non-target top-level calls" do
    src = <<-FAM
      SomethingElse(name="x")
      App(appid="only", name="Only", apptype=FlipperAppType.APP)
      FAM
    entries = Quartz::FAM::Parser.parse(src)
    entries.size.should eq 1
    entries.first.appid.should eq "only"
  end
end
