# TODO

Open issues from the plan 1 and plan 2 reviews. Done items are removed. The history is in git and in the SDD ledger, which is git-ignored.

## Minor: code

- [ ] Consider an upstream issue for pact-reference: pact_models `calc_content_type` (`v4/mod.rs:68`) indexes `v[0]` of a Content-Type header without a bounds check, so an empty header aborts the process.
- [ ] The pact_models matcher-expression parser (`matching(...)` strings) has not been audited for panics.

## GraphQL

There is no Pact plugin for GraphQL. GraphQL is tested as plain HTTP: a `POST` whose body holds `query`, `variables` and `operationName`. Pact JS and Pact Go only add a builder on top (`GraphQLInteraction`).

- [ ] Acceptance test for a GraphQL consumer: a `POST /graphql` interaction built with `PactEx.HTTP`, with variables and a response body that uses matchers.
- [ ] Acceptance test for a GraphQL provider: verify the pact from the consumer test against a small GraphQL endpoint.
- [ ] Decide on a `PactEx.GraphQL` builder, based on what the tests show. Its main value: it turns `query` into a `regex` that ignores whitespace, so reformatting the query in the client does not break the contract. Pact JS does the same.
- [ ] Document GraphQL in the README, and move it to "Implemented" in `FEATURES.md`.

## Minor: tests

- [ ] `large_body_test.exs`: the `dirty > 0` assertion could false-pass on an unrelated dirty GC. Comparing with a tiny scan did not work: the busy time counts all dirty CPU work in the VM, and on macOS the noise of a tiny scan was larger than the cost of a big one (CI failed on both macOS jobs). Needs another way to tell where a NIF ran.
- [ ] Builder tests whose loops don't name the failing value: `assert_raise ArgumentError` inside a `for` (for example the `argument validation` loops in `http_test.exs`) fails without saying which input. Also, an out-of-range port and a NUL byte raise a bare `argument error` from the NIF (`BadArg`), so their tests cannot assert a message. Give those errors a message, or accept it.
- [ ] Move the older test-support modules from the global namespace to `PactEx.Test` (new ones already go there, see plan 3). Each move renames the module, its file under `test/support/`, and every use (add an alias, Credo's `AliasUsage` asks for it):
  - `PactFile` (`test/support/pact_file.ex`)
  - `AnimalClient` (`test/support/animal_client.ex`)
  - `PluginProcesses` (`test/support/plugin_processes.ex`)
  - `CollidingRoot` (`test/support/colliding_root.ex`)
  - `PactEx.AbortCases` (`test/support/abort_cases.ex`) to `PactEx.Test.AbortCases`
  - `consumer_test.exs` keeps its own `read_pact`: use `PactFile` there.
  `Routeguide.*` (`test/support/route_guide.ex`) is generated gRPC code and stays.
