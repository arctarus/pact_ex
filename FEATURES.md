# Features

What pact_ex supports, compared with the Pact specification (V1–V4) and with pact_ffi 0.5.12.

Every matcher and generator can also be written by hand in the pact_ffi integration JSON format
(`%{"pact:matcher:type" => ...}` or a `matching(...)` string). A missing helper therefore means extra typing,
not a missing feature, unless the item says otherwise.

## Implemented

### Pact
- Specification versions V2, V3 and V4 (`PactEx.new/3`, `:spec`).
- Pact file written to `:pact_dir`, merged with an existing file or overwritten.
- Plugins (`PactEx.Pact.using_plugin/3`), installed automatically when the test runs.
- pact_ffi logging to stdout, stderr or a file (`PactEx.Log.init/1`).

### HTTP consumer
- Mock server on a chosen host and port.
- Request method, path (string or matcher), query parameters and headers (repeated values, matchers).
- Bodies: JSON, XML, form URL-encoded, plain text and binary.
- Plugin contents in a body (for example protobuf over HTTP).
- Provider states, several per interaction, with parameters.
- Mismatch report when the test fails (`PactEx.MismatchError`).

### GraphQL
- Request builder (`PactEx.GraphQL.with_request/3`) and a query matcher that ignores formatting
  (`PactEx.GraphQL.query/1`). No plugin needed: GraphQL is plain HTTP.
- Covered by consumer tests and by a provider verification against an Absinthe server.

### Messages
- Asynchronous messages with contents, metadata and provider states.
- Synchronous messages (request and responses), including plugin transports such as gRPC.

### Plugins
- protobuf (0.8.x): protobuf bodies over HTTP, protobuf messages, and gRPC on the consumer and provider sides.
  Covered by acceptance tests.

### Matchers (`PactEx.Matchers`)
- `like` (type), `each_like` (min and max), `regex`, `each_key`, `integer`, `decimal`, `boolean`, `datetime`,
  `include`, `number`, `equality`, `null`, `date`, `time`, `values`, `each_value`.
- V4 rules: `array_contains`, `not_empty`, `semver`. pact_ffi writes them into a V2 or V3 pact file too,
  where a reader that only knows that version may ignore or reject them.
- `values` ignores the keys, but each value must equal the example value. Use `each_value` for a type or a pattern.

### Generators (`PactEx.Generators`)
- `from_provider_state` (with `:data_type`), `mock_server_url`, `uuid` (all four formats), `random_int`,
  `random_decimal`, `random_hex`, `random_string`, `random_boolean`, `from_regex`, `current_date`,
  `current_time` and `current_datetime` (with `:expression`). `with_generator/3` adds any other generator type.
- Work in a body, path, query value and header. Covered by consumer tests and by a provider verification that
  takes the ids from the state handler.
- V2 pacts have no generators: the mock server generates, but the pact file does not record them.

### Provider verifier
- Pact sources: files, directories, URLs and a Pact Broker.
- Broker: consumer version selectors, consumer version tags, pending pacts, WIP pacts, token or basic auth.
- Verification results published with provider version, branch, tags and build URL.
- Provider states through a callback (`:state_handler`) or a state change URL, with teardown.
- Message providers per description, plus a fallback.
- Extra provider transports (for example gRPC through a plugin).
- Filters by description, provider state, interactions without a state, and consumers.
- Custom headers, request timeout, disabling TLS certificate checks.
- Fail when no pacts are found (`no_pacts_is_error`).

## Not implemented

### Specification
- `content_type` matcher: it compares the bytes of a binary body with a MIME type, so it is not a matcher map.
  Needs an option on binary bodies (`pactffi_with_binary_file`).
- Several rules combined on one path (`combine: AND/OR`): no helper, untested as a raw map.
- Status code matcher (V4): the response status accepts only an integer, so "any 2xx" cannot be expressed.
- V4 interaction attributes: `pending`, `key`, comments and test name.
- Multipart bodies.
- HTTP, message and sync-message interactions in one V4 pact file: should work through the file merge, untested.

### Plugins
The plugin support is generic, so these plugins should load like protobuf. No test proves it yet.
- csv (0.1.x): CSV contents. Uses plugin interface v2, which no pact_ex test exercises.
- avro (0.1.x): Avro contents. Needs a JVM (11 or later).
- mcp (0.2.x): Model Context Protocol.

### Consumer and mock server
- TLS mock server (the transport is always `http`).
- Pact metadata in the pact file (`pactffi_with_pact_metadata`).
- Mock server logs for debugging (`pactffi_mock_server_logs`).

### Generators
- A V2 pact drops generators without a warning (pact_ffi does it). pact_ex does not reject them.
- `mock_server_url` is not tested in a provider verification. It only runs in the mock server.
- The `:expression` option and the date and time formats of `current_*` are tested against the mock server
  only, not against the verifier.
- The error for a missing `from_provider_state` value is a plain status or body mismatch: it does not say that
  the state handler returned no value.

### Provider verifier
- Sending the provider state as query parameters instead of a body (always sent as a body).
- Following redirects (`pactffi_verifier_set_follow_redirects`).
- Verifier logs (`pactffi_verifier_logs`).
- Request filter to change each request before it reaches the provider. pact_ffi has no hook for it, so only
  `custom_headers` is possible.

### Broker workflow
- Publishing consumer pacts to a broker.
- `can-i-deploy`, `record-deployment` and `record-release`.

These are not in pact_ffi. Other Pact libraries use the `pact-broker` CLI for them.
