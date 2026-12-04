defmodule PactEx.BodyGen do
  @moduledoc """
  StreamData generators for bodies, shared by the property tests.

  `description/0` biases the keys towards the ones pact_ffi reads in an XML or
  form description. With arbitrary keys a generator almost never builds the
  shapes that make pact_ffi panic or drop data.
  """

  import StreamData

  @keys ~w(root name children content attributes examples pact:matcher:type value variants)

  @doc "Any JSON value: null, booleans, integers, floats, strings, lists and string-keyed maps."
  @spec json() :: StreamData.t(term())
  def json do
    tree(scalar(), fn child ->
      one_of([
        list_of(child, max_length: 4),
        map_of(string(:printable, max_length: 6), child, max_length: 4)
      ])
    end)
  end

  @doc "A JSON map whose keys are mostly the ones pact_ffi reads in a description."
  @spec description() :: StreamData.t(map())
  def description do
    any =
      tree(
        one_of([scalar(), member_of(["arrayContains", "type", "regex"])]),
        fn child ->
          one_of([list_of(child, max_length: 3), map_of(key(), child, max_length: 4)])
        end
      )
      |> map(fn
        map when is_map(map) -> map
        other -> %{"root" => other}
      end)

    frequency([{1, any}, {1, map(element(), &%{"root" => &1})}])
  end

  # Close to a valid XML element: most have a "name", and "children" holds more of them.
  defp element do
    fields =
      map_of(key(), one_of([scalar(), member_of(["arrayContains", "type"])]), max_length: 3)

    leaf =
      frequency([{3, map(fields, &Map.put(&1, "name", "e"))}, {1, fields}])

    tree(leaf, fn child ->
      map(tuple({leaf, list_of(child, max_length: 3)}), fn {map, children} ->
        Map.put(map, "children", children)
      end)
    end)
  end

  defp key, do: frequency([{4, member_of(@keys)}, {1, string(:alphanumeric, max_length: 4)}])

  defp scalar do
    one_of([
      constant(nil),
      boolean(),
      integer(),
      # 10_000 is the default limit of copies, so nested counts go past it.
      member_of([-1, 10_000, 18_446_744_073_709_551_615, 18_446_744_073_709_551_616]),
      float(),
      string(:printable, max_length: 6)
    ])
  end
end
