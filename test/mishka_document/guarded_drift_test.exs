# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.GuardedDriftTest do
  @moduledoc """
  A field a Document resource declares with guarded_struct and its Ash attribute say the same thing:
  the same length (a text's or a list's `min_length`/`max_length`, a number's `min`/`max`), the
  same choices and the same required-ness. Two different bounds for one field mean one of them is
  never the one that refuses, and an agent reading the hub's schema meets the wrong one.
  """
  use ExUnit.Case, async: true

  alias GuardedStruct.AshResource.Info, as: Guarded
  alias GuardedStruct.Derive.ValidationDerive

  test "every guarded_struct field agrees with its Ash attribute" do
    resources =
      for module <- Application.spec(:mishka_document, :modules),
          Code.ensure_loaded?(module),
          Ash.Resource.Info.resource?(module),
          GuardedStruct.AshResource in Spark.extensions(module),
          do: module

    assert resources != []

    drift =
      for resource <- resources,
          field <- Guarded.fields(resource),
          %{} = attribute <- [Ash.Resource.Info.attribute(resource, field)],
          said <- disagreements(resource, field, attribute),
          do: {resource, field, said}

    assert drift == []
  end

  defp disagreements(resource, field, attribute) do
    meta = Guarded.field(resource, field)
    ops = meta |> get_in([:__derive_ops__, :validate]) |> List.wrap() |> Enum.flat_map(&stated/1)
    enforced = field in (Guarded.information(resource)[:enforce_keys] || [])

    lengths(attribute, ops) ++
      choices(attribute, ops) ++
      if((enforced or meta[:enforce] == true) and attribute.allow_nil?, do: [:required], else: [])
  end

  defp stated(%{optional: inner}) when is_list(inner), do: Enum.flat_map(inner, &stated/1)
  defp stated({_op, _value} = op), do: [op]
  defp stated(_op), do: []

  defp lengths(%{type: type, constraints: constraints}, ops) do
    for {bound, key} <- [min_len: :min, max_len: :max],
        ash_key = length_key(type, key),
        ash = ash_key && constraints[ash_key],
        guarded <- Keyword.get_values(ops, bound),
        is_integer(ash) and is_integer(guarded) and ash != guarded,
        do: {bound, ash: ash, guarded_struct: guarded}
  end

  defp length_key({:array, _type}, key), do: :"#{key}_length"

  defp length_key(type, key) when type in [Ash.Type.String, Ash.Type.CiString],
    do: :"#{key}_length"

  defp length_key(type, key) when type in [Ash.Type.Integer, Ash.Type.Float], do: key
  defp length_key(_type, _key), do: nil

  defp choices(%{type: type, constraints: constraints}, ops) do
    with listed when not is_nil(listed) <- Keyword.get(ops, :enum),
         [_ | _] = ash <- constraints[:one_of] || enum_values(type),
         guarded = listed |> values() |> sorted(),
         false <- guarded == sorted(ash) do
      [{:enum, ash: ash, guarded_struct: guarded}]
    else
      _same -> []
    end
  end

  defp enum_values(type) when is_atom(type) do
    if Code.ensure_loaded?(type) and function_exported?(type, :values, 0), do: type.values()
  end

  defp enum_values(_type), do: nil

  defp values(listed) when is_list(listed), do: listed

  defp values(listed) when is_binary(listed),
    do:
      listed
      |> String.split("[", parts: 2)
      |> List.last()
      |> then(&ValidationDerive.convert_enum("[" <> &1))

  defp sorted(values), do: values |> Enum.map(&to_string/1) |> Enum.sort()
end
