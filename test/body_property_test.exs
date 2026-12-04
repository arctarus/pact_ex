defmodule PactEx.BodyPropertyTest do
  @moduledoc """
  No generated XML or form body may abort the VM.

  The same invariant as the abort matrix (`test/abort_matrix_test.exs`), on
  generated bodies instead of hand-written ones: `PactEx` either refuses the
  body with a `-101` error, or the mock server starts and answers. A panic in
  pact_ffi aborts the OS process, so the bodies run in a child `mix run`.
  """

  use ExUnit.Case, async: false

  alias PactEx.BodyGen
  alias PactEx.HTTP

  @moduletag :abort_matrix
  @moduletag timeout: 600_000

  @script "test/support/abort_cases/property.exs"
  @runs 200

  test "no generated XML or form body aborts the VM", %{test: test} do
    # shortcut: no shrinking across an abort. Copy the reported body into
    # `AbortCases.fixed/0` and shrink it by hand.
    seed = ExUnit.configuration()[:seed]

    body =
      StreamData.tuple({
        StreamData.member_of(["application/xml", "application/x-www-form-urlencoded"]),
        StreamData.one_of([
          BodyGen.description(),
          StreamData.map(BodyGen.description(), &JSON.encode!/1)
        ])
      })

    # One list under one seed: `seeded/2` gives the same value at every step of
    # `Enum.take/2`, so taking from it would test a single body.
    bodies =
      body
      |> StreamData.list_of(length: @runs)
      |> StreamData.resize(20)
      |> StreamData.seeded(seed)
      |> Enum.at(0)

    path = Path.join(System.tmp_dir!(), "pact_ex_property_#{System.unique_integer([:positive])}")
    File.write!(path, :erlang.term_to_binary(Enum.map(bodies, &interaction/1)))
    on_exit(fn -> File.rm(path) end)

    {output, status} =
      System.cmd("mix", ["run", "--no-compile", "--no-deps-check", @script],
        env: [{"MIX_ENV", "test"}, {"PROPERTY_CASES", path}],
        stderr_to_stdout: true
      )

    tried = Regex.scan(~r/^PROPERTY_TRY (\d+)$/m, output, capture: :all_but_first)

    if status != 0 or output =~ "fatal runtime error" do
      last = tried |> List.last([nil]) |> hd()
      body = if last, do: Enum.at(bodies, String.to_integer(last))

      flunk("""
      #{test}: the child exited #{status} (seed #{seed}) while running body #{inspect(last)}:

      #{inspect(body, pretty: true, limit: :infinity)}

      #{String.slice(output, -600, 600)}
      """)
    end

    results = Regex.scan(~r/^PROPERTY_RESULT (\d+) (.*)$/m, output, capture: :all_but_first)
    assert length(results) == @runs

    for [index, outcome] <- results, outcome not in [":ok", "{:error, -101}"] do
      flunk(
        "body #{index}: unexpected outcome #{outcome}: #{inspect(Enum.at(bodies, String.to_integer(index)))}"
      )
    end
  end

  defp interaction({content_type, body}) do
    HTTP.interaction("property case")
    |> HTTP.with_request(:get, "/x")
    |> HTTP.will_respond_with(200, body: body, headers: %{"Content-Type" => content_type})
  end
end
