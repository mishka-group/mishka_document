# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Plugins.AgentActionsTest do
  @moduledoc """
  `MishkaDocument.Plugins.AgentActions` against the core's contract: every action of
  `MishkaDocument` is declared or skipped with a reason, every declared map names a real action
  and its real master twin, no name is declared twice, and every action carries a description of
  its own.
  """
  use MishkaCmsCore.Test.AgentActionsCase,
    plugin: MishkaDocument.Plugins.AgentActions,
    summaries: :required
end
