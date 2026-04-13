# Quartz Extension Points

`Quartz::Ext` is an in-process registry of pluggable components. Four kinds
are defined:

- `:transport` — byte-level link to a device (serial, BLE, sim, custom).
- `:sdk_source` — resolver that hands back an SDK root for a variant/channel.
- `:signal_decoder` — parser for a `.sub`/`.nfc`/`.ir`/custom container.
- `:build_driver` — compiler frontend that turns an app dir into a `.fap`.

## Authoring a plugin

Create a Crystal file, require Quartz, and call `Quartz::Ext.register`
at load time. Conventionally the file lives at
`~/.config/quartz/ext/<name>.cr`; Quartz lists those paths via
`Quartz::Ext.discover_paths` so your host binary can `require` them, but
Quartz itself does not eval them.

The registry holds plugin classes (not instances). Callers fetch the
class via `get` and construct instances themselves when needed.

## API

```crystal
Quartz::Ext.register(:transport, "my_tcp", MyTcpTransport)
Quartz::Ext.get(:transport, "my_tcp")   # => "MyTcpTransport"
Quartz::Ext.list(:transport)            # => ["my_tcp"]
```

`get` returns the registered class's name (a `String`) rather than the
`Class` itself. Crystal does not allow `Class` values inside generic
containers, so the registry stores fully-qualified class names and
leaves instantiation to the caller (who holds a reference to the class
in scope where it was registered).

Registering the same `(kind, name)` twice raises
`Quartz::Ext::DuplicateName`. An unknown kind raises
`Quartz::Ext::UnknownKind`.

## Examples

### 1. Transport

```crystal
class TcpTransport
  def initialize(@host : String, @port : Int32); end
  def open; end
  def close; end
  def read(n : Int32) : Bytes; Bytes.new(0); end
  def write(bytes : Bytes) : Nil; end
end

Quartz::Ext.register(:transport, "tcp", TcpTransport)
```

### 2. SDK source

```crystal
class LocalSdkSource
  def resolve(variant : Quartz::SDK::Variant, channel : String) : Path
    Path["/opt/flipperzero-firmware"]
  end
end

Quartz::Ext.register(:sdk_source, "local_checkout", LocalSdkSource)
```

### 3. Signal decoder

```crystal
class ZwaveDecoder
  EXT = ".zwave"
  def self.load(path : String)
    raw = File.read(path)
    {filetype: "Flipper Z-Wave File", body: raw}
  end
end

Quartz::Ext.register(:signal_decoder, "zwave", ZwaveDecoder)
```

### 4. Build driver

```crystal
class BazelDriver
  def initialize(@app_dir : String); end
  def compile
    Process.run("bazel", ["build", "//..."], chdir: @app_dir)
    Path[@app_dir, "bazel-bin", "app.fap"]
  end
end

Quartz::Ext.register(:build_driver, "bazel", BazelDriver)
```

### 5. Transport (mock, for specs)

```crystal
class MemoryTransport
  getter writes = [] of Bytes
  def open; end
  def close; end
  def read(n); Bytes.new(n); end
  def write(b); @writes << b; end
end

Quartz::Ext.register(:transport, "memory", MemoryTransport)
```
