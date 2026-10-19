# MR-05 notification Broadcast successor drafts

`mr05_notification_broadcast.sql` is unversioned and non-executable. It requires both effective MR-05 private Broadcast packages, the customer and staff notification tables, their protected read contracts, and the approved MR-04 notification successors. The integration owner must verify effective function definitions, grants, Realtime policy composition, applied history, and reserved versions before assigning a migration version.

Deploy after the effective MR-05 emitter insert-authority package and after every notification producer that must publish through the table triggers. Application subscription wiring may deploy before this database successor because protected reads remain authoritative and unavailable Realtime delivery is only a refresh hint.
