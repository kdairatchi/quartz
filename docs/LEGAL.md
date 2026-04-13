# Quartz Signal Legal Gate

Capturing radio, NFC, IR, RFID, and iButton signals is generally a passive act.
**Retransmitting** them can cross legal lines depending on jurisdiction:

- Unauthorized transmission on licensed bands (FCC Part 15, CEPT, etc.)
- Unauthorized access to access-control systems (CFAA, Computer Misuse Act)
- Wire fraud when used against payment or identity tokens
- Breach of contract / trespass against corporate facilities

Quartz does not — and cannot — make these determinations for you. What it
*does* do is force an explicit, two-factor acknowledgement before any replay
code path runs.

## The two gates

Both must pass or `Quartz::Signal::Legal.replay!` raises `LegalError`:

1. **ACK env var**
   ```
   export QUARTZ_REPLAY_ACK=I_OWN_THIS_SIGNAL
   ```
   Session-scoped. Typing the token is the operator's attestation that they
   own or are authorized to transmit the signal in question. The literal
   string is chosen to be inconvenient to set accidentally.

2. **Per-signal confirmation callback**
   ```crystal
   Quartz::Signal::Legal.on_confirm do |kind, opts|
     prompt_user("Replay #{kind} #{opts.inspect}? [y/N]") == "y"
   end
   ```
   A programmatic hook; in CLIs this is usually a y/N prompt, in test
   harnesses a stubbed `true`, in services a policy engine.

## Call sites

Every transmit / emulate / clone / write primitive must top-call:

```crystal
Quartz::Signal::Legal.replay!(:sub_ghz, {"name" => capture.name})
```

If you add a new replay path, add its kind to `Legal::KINDS` and wire the
gate. Do not ship a replay primitive without it.

## What the gate does NOT protect against

- Lying in the confirm callback
- Setting the ACK token under false pretenses
- Jurisdictional differences this doc does not enumerate
- Downstream misuse of captures shared via federated taps

The gate is a speed bump and an audit trail, not a compliance program. The
operator is responsible for the law that applies to them.
