# Runs the interactions stored in the file named by the PROPERTY_CASES
# environment variable, one after the other, in this process. See
# test/body_property_test.exs. The line before each run names the input, so
# when pact_ffi aborts the VM the parent knows which one did it.
"PROPERTY_CASES"
|> System.fetch_env!()
|> File.read!()
|> :erlang.binary_to_term()
|> Enum.with_index()
|> Enum.each(fn {interaction, index} ->
  IO.puts("PROPERTY_TRY #{index}")
  IO.puts("PROPERTY_RESULT #{index} " <> inspect(PactEx.AbortCases.outcome(interaction)))
end)
