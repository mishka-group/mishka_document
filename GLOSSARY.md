# Glossary

One word for one thing. The words of a tenant are the host's.

| Word | Meaning |
|---|---|
| Site | a tenant of the CMS; its rows carry `site_id` |
| Master user | a user with no `site_id`: reaches every site, limited by permissions |
| Site user | a user of one site: reads and writes only that site |
| Global record | a row with no `site_id`, seen by every site and written only by a master; the documentation has none |
| Document | one documentation with its versions, `MishkaDocument.Workspace`. Code and the API say **workspace**, the admin and the site say document |
| Version | one release of a document, `MishkaDocument.WorkspaceVersion`, with pages of its own |
| Page | one page of a version, `MishkaDocument.Section`. Code and the API say **section** |
| Front page | the page of a version that is read at the document's own address |
| Group | a page that is only a heading in the contents, with no address, unless it is given a page of its own |
| Note | a remark on a place in a page, `MishkaDocument.Note` |
| Draft | a proposed page or note, `SectionDraft` or `NoteDraft`; approved by both reviews, it writes the real one |
| Lineage | which version was cloned from which, `MishkaDocument.WorkspaceVersionLineage`; a detach deletes it |
| Edition | one language of a document or a page; the editions of one share `language_group_id` |
| Lock | the permissions a document or a page asks of its reader; a page without one takes the nearest above it, then its document's |
