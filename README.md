# PyPI Infrastructure

Primarily used for terraform configuration.

## Warehouse health checks

Fastly checks the two Warehouse processes separately:

* `Application` checks `/_health/web`, routed to `web`.
* `Application_API` checks `/_health/api`, routed to `web-api`.

Fastly sends `/simple…`, `/pypi/…/json…`, and `/_health/api` (with optional
`/…` suffixes) to the API backend. Matching ignores case, just like ingress.
Keep both sets of rules in sync. Uploads use a separate service and are unchanged.

## Optional file withdrawals

The file hosting module leaves `enable_file_withdrawals` off by default.
Enabling it adds an empty Fastly dictionary and two VCL snippets. Operators
manage entries separately from Terraform. A match returns a non-cacheable
410 for GET and HEAD before cache lookup, origin selection or stale delivery.
Authenticated purges still follow the existing service rules.

Each withdrawal needs two entries in `withdrawn_files`. Use the lowercase
SHA-256 hex digest of the decoded, case-sensitive path including the leading
`/packages/`, and a separate digest for that path with `.metadata` appended.
Exclude the host and query. Preserve literal plus signs. Set both values to
`1`. The check uses key presence, so changing a value to `0` keeps the block.
Keep individual paths, keys and credentials out of configuration and state.

Test on a non-production service with a synthetic file first. Confirm both
entries have propagated before retiring active origin objects and issuing
hard purges. Check HEAD, GET and range requests for 410 and the
`X-PyPI-Withdrawn: 1` header. Verify a different file still downloads.
The snippets alone cannot verify propagation, retire objects or purge
cached variants. Keep the dictionary and checks in place while any entry
is needed. Disabling them could expose cached copies again.

Run `python3 terraform/file-hosting/tests/withdrawal.py` with Falco v2.3.0
on PATH to lint and exercise the snippets offline.
