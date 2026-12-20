# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_document/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaDocument.Plugins.AgentActions do
  @moduledoc """
  Every action of the documentation an agent may call, on the core's `"agent:actions"` event
  (`MishkaCmsCore.Agent.Actions`): each action of each resource of `MishkaDocument` becomes one
  plain map named `document:<resource>:<action>`, paired with its `master_` twin, unless it is
  skipped below with the reason why. The CMS hub reads the maps and runs them as the person the
  agent acts for, so the resources' own policies decide what that person may do, as in the admin.

      MishkaCmsCore.Agent.Actions.lookup("document:workspace_version:publish")
      #=> %{name: "document:workspace_version:publish", resource: MishkaDocument.WorkspaceVersion,
      #     action: :publish, master_action: nil, type: :update, group: "content",
      #     open_to: :staff, rule: :ask, ...}

  `MishkaDocument.Plugins.AgentOperations` (receipts) and `MishkaDocument.Plugins.HubTools`
  (public reads with no sign-in) stay beside it; a hand-written operation of the same name keeps
  its name and its receipt.

  ## Rules

  A rule is the least a reader of the event asks before the action runs; a site may ask for more,
  never for less.

    * `:person` — only a person runs it, never an agent alone, because it cannot be undone:
      every `permanent_destroy` (a document, a page, a note, a draft of either, a tag, an issue,
      an issue comment), a version's `destroy` (it removes the version with its pages, there is no
      archive of a version) and a version's `detach` (it deletes the version's lineage rows, which
      only a new clone writes again).
    * `:ask` — a person says yes first, because readers see the result at once:
      * a version's `publish` and `mark_as_latest`, and its `create` and `update`, which take the
        status, the publication time and the latest mark readers are shown;
      * a document's `create`, `update` and `unarchive` (an active document is on the site) and
        `destroy` (archiving takes it off);
      * a page's and a note's `create`, `update`, `restore_version`, `restore_version_api` and
        `destroy`: an approved page or note is what readers read, and archiving one takes it off;
      * a page draft's and a note draft's `update`: approved by both reviews, it writes its page
        or note;
      * a tag's `create`, `update`, `destroy`, `unarchive`, `assign_sections`, `add_section` and
        `remove_section`, and a page tag's `assign` and `destroy`: tags are listed and shown on
        the pages readers read.

  A document's and a page's `regenerate_share_card` draws its share card again in the background, as
  the Regenerate button of its Share image field does; it changes no row and carries no rule.

  Everything else carries no rule and takes the reader's default for its kind of change: reads,
  drafts, issues and their comments, archiving and bringing back what readers do not see (a draft,
  an issue, a comment; a page or a note comes back waiting for review), a version's `clone` (a new
  draft version), bookmarks and follows (a person's own, made again the same way).

  ## Skipped

  Each skip below says why; `MishkaDocument.Plugins.AgentActionsTest` fails when an action is
  neither declared nor skipped.
  """

  alias MishkaDocument.{
    EventLog,
    Issue,
    IssueComment,
    Note,
    NoteDraft,
    Section,
    SectionBookmark,
    SectionDraft,
    SectionTag,
    SectionView,
    Tag,
    Workspace,
    WorkspaceFollower,
    WorkspaceVersion,
    WorkspaceVersionLineage
  }

  @history "the paper trail's history of its record, written on every change of it; an agent reads it with get_with_versions and goes back to one with restore_version"
  @every_site "reads every site's rows past the tenant, for the extension's own relationships and lookups; a master reads them with master_read"
  @cloned "a step of a version's clone (document:workspace_version:clone), which copies every page with its notes, tags, lineage and language group in one go"
  @applied "stamped by the draft's own approval (its update), when it writes its page or note"

  use MishkaCmsCore.Agent.Actions,
    domains: [MishkaDocument],
    group: "content",
    skip: [
      {Section.Version, :all, @history},
      {Note.Version, :all, @history},
      {SectionDraft.Version, :all, @history},
      {NoteDraft.Version, :all, @history},
      {Workspace, [:read_any], @every_site},
      {WorkspaceVersion, [:read_any], @every_site},
      {Section, [:read_any], @every_site},
      {Note, [:read_any], @every_site},
      {SectionDraft, [:read_any], @every_site},
      {Tag, [:read_any], @every_site},
      {Section, [:copy, :copy_language_group], @cloned},
      {Note, [:copy], @cloned},
      {Section, [:detach_source],
       "a step of a version's detach (document:workspace_version:detach), which unties every page of the version at once"},
      {SectionDraft, [:mark_applied], @applied},
      {NoteDraft, [:mark_applied], @applied},
      {WorkspaceVersionLineage, [:create, :update, :destroy],
       "written by a version's clone and removed by its detach, so a row always says where a version came from; a hand-written one would misstate it"},
      {SectionTag, [:create],
       "takes no input; assign is the create that tags a page, held to the page's site"},
      {SectionBookmark, [:destroy], "the same delete as remove, which is the one declared"},
      {WorkspaceFollower, [:destroy], "the same delete as unfollow, which is the one declared"},
      {SectionView, [:create], "counted by the page view, not by a person"},
      {EventLog, [:create],
       "written by the event log itself for every logged action, never by hand"},
      {EventLog, [:replay],
       "rebuilds every document table from the log, an operator's repair run from the console"}
    ],
    rules: [
      {Workspace, :permanent_destroy, :person},
      {Section, :permanent_destroy, :person},
      {Note, :permanent_destroy, :person},
      {SectionDraft, :permanent_destroy, :person},
      {NoteDraft, :permanent_destroy, :person},
      {Tag, :permanent_destroy, :person},
      {Issue, :permanent_destroy, :person},
      {IssueComment, :permanent_destroy, :person},
      {WorkspaceVersion, :destroy, :person},
      {WorkspaceVersion, :detach, :person},
      {WorkspaceVersion, :publish, :ask},
      {WorkspaceVersion, :mark_as_latest, :ask},
      {WorkspaceVersion, :create, :ask},
      {WorkspaceVersion, :update, :ask},
      {Workspace, :create, :ask},
      {Workspace, :update, :ask},
      {Workspace, :destroy, :ask},
      {Workspace, :unarchive, :ask},
      {Section, :create, :ask},
      {Section, :update, :ask},
      {Section, :restore_version, :ask},
      {Section, :restore_version_api, :ask},
      {Section, :destroy, :ask},
      {Note, :create, :ask},
      {Note, :update, :ask},
      {Note, :restore_version, :ask},
      {Note, :restore_version_api, :ask},
      {Note, :destroy, :ask},
      {SectionDraft, :update, :ask},
      {NoteDraft, :update, :ask},
      {Tag, :create, :ask},
      {Tag, :update, :ask},
      {Tag, :destroy, :ask},
      {Tag, :unarchive, :ask},
      {Tag, :assign_sections, :ask},
      {Tag, :add_section, :ask},
      {Tag, :remove_section, :ask},
      {SectionTag, :assign, :ask},
      {SectionTag, :destroy, :ask}
    ]
end
