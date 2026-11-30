# audit-log-bucket

Creates the Object Lock audit bucket and its KMS key. Run it in the separate logging account, so the account being audited cannot erase its own logs. Off by default (`enabled = false`).

Requirements when enabled: the management account ID (`management_account_id`) and the organization trail it will write from. The bucket has `prevent_destroy` set.
