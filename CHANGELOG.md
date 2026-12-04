# Changelog

## Unreleased

- The copies pact_ffi builds of one XML element are limited to 10 000 by
  default. pact_ffi builds an element `"examples"` times in memory and the
  counts of nested children multiply, so a count that fits a u64 (up to
  18446744073709551615), or a few nested counts, never finished and used all
  the memory of the machine. More copies now return a `-101` error that names
  `max_examples`, the new option of `PactEx.Consumer.start_mock_server/3` and
  `run/4` that raises the limit. Message contents use the default and cannot
  raise it.
- Generators: `PactEx.Generators` makes a new value on each call. It has
  `from_provider_state/3` (the verifier takes the value, such as an id, from
  the `{:ok, map}` of the state handler), `uuid/1`, the `random_*` helpers,
  `from_regex/2`, `current_date/3`, `current_time/3`, `current_datetime/3`,
  `mock_server_url/2` and `with_generator/3` for any other type. They work in
  bodies, paths, query values and headers. A V2 pact does not record them.
- Matcher helpers in `PactEx.Matchers`: `number/1`, `equality/1`, `null/0`,
  `date/2`, `time/2`, `values/1`, `each_value/2` and, for V4 pacts,
  `array_contains/1`, `not_empty/1` and `semver/1`. `each_like/2` takes
  `:max`.
- GraphQL: `PactEx.GraphQL.with_request/3` builds a GraphQL request, and
  `PactEx.GraphQL.query/1` matches a query by its GraphQL tokens, so a client
  can reformat the query without breaking the contract. GraphQL needs no
  plugin: the provider side is an ordinary HTTP verification.

## 0.3.1 - 2026-11-27

- Usage rules for AI agents. The package ships `usage-rules.md` and four
  sub-rules (`consumer`, `messages`, `plugins`, `verifier`) that
  [`usage_rules`](https://hexdocs.pm/usage_rules) can inline in `AGENTS.md` or
  turn into a skill. The README shows how.
- Accept `rustler_precompiled` 0.8 and later, not only 0.10.

## 0.3.0 - 2026-11-10

- CI tests OTP 27 and 28 only. OTP 26 is out of the test matrix, because the
  test dependencies of the gRPC server need OTP 27. `pact_ex` itself does not
  need OTP 27, and the precompiled NIFs are still built for the older OTP
  versions.
- Provider verification: `PactEx.Verifier.verify/1` and `verify!/1`, with
  pacts from files, directories, URLs or a Pact Broker. Provider states go
  through a `:state_handler` function (or your own `:state_change_url`), message
  providers through `:message_providers`, and plugin transports such as gRPC
  through `:transports`. Results can be published to the broker. A failing
  verification returns a `PactEx.VerificationError` with the report and the
  reasons that your callbacks gave. A verification that ran no interaction is an
  error, for every source. The state handler and the message providers need the
  optional dependencies `:plug` and `:bandit`.
- `SyncMessage.run/4` returns a `-101` error when `with_plugin_contents/2` is
  combined with `with_request/3` or `will_respond_with/3`. It used to drop the
  request and the responses without a word.
- `scripts/install-protobuf-plugin.sh` pins the SHA-256 of the plugin binary
  for each OS and architecture, not only the manifest.
- `using_plugin` on a pact whose plugins were already unloaded returns code
  `-103`. It used `2`, which also means "failed to load the plugin".

## 0.2.0 - 2026-11-08

- Async messages: `PactEx.Message` and `PactEx.Message.Reified`.
  `Message.run/4` and `run!/4` build the message, call your function with the
  reified contents and write the pact in merge mode. Messages need a V4 pact.
- Sync messages: `PactEx.SyncMessage` and `PactEx.SyncMessage.Generated`, with
  one request and any number of responses, each with its own content type.
- Pact plugins: `PactEx.using_plugin/3`, `PactEx.Plugin` and
  `PactEx.PluginContents`. `PactEx.Plugin.contents/2` is a request, response or
  message body that a plugin builds. It works with HTTP interactions and with
  both kinds of message. The plugins of a pact are loaded when a run starts and
  always unloaded when it ends, also when your function raises.
- gRPC transport: `SyncMessage.run/4` with `transport: "grpc"` starts the
  mock server that the protobuf plugin provides, and checks it as
  `Consumer.run/4` does.
- A message or response body that a plugin builds as binary (protobuf) reaches
  your function as raw bytes.
- `scripts/install-protobuf-plugin.sh` installs the protobuf plugin 0.8.1 for
  CI and for a checkout of this repository. The tests that need a plugin are
  skipped when it is not installed.
- Plugins are not tested on macOS in CI: the plugin driver sometimes hangs
  there while it starts a plugin. See the README.
- `PactEx.Consumer.run/4` returns `{:error, %PactEx.Error{code: -102}}` when
  the mock server reports a failed match without mismatch details, for
  example when it was already stopped. It used to return an empty
  `PactEx.MismatchError`.
- `PactEx.MismatchError` messages include the `error` field that plugin mock
  servers report.
- The NIFs that build pacts and interactions run on dirty IO schedulers, so a
  large body or a wait on pact_ffi's global lock no longer blocks a normal
  scheduler. Pacts are freed on a background thread.

## 0.1.0 - 2026-10-23

First release.

- HTTP consumer tests: `PactEx.new/3`, `PactEx.HTTP`, `PactEx.Consumer.run/4`
  and `run!/4`, `PactEx.Consumer.start_mock_server/3` and `PactEx.MockServer`.
- Matchers in `PactEx.Matchers`.
- Native log setup with `PactEx.Log.init/1`.
- Precompiled NIFs for `aarch64`/`x86_64` on macOS, Linux (glibc) and Linux
  (musl), for NIF versions 2.16 and 2.17.
