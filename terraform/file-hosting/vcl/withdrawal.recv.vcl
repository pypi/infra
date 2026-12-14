# Run on every read, including restarts and shield reads. Leave authenticated
# purge requests alone. The parent vcl_recv has already stripped the query.
if ((req.request == "GET" || req.request == "HEAD") &&
    req.url.path ~ "^/packages/") {
    # Preserve literal plus signs, matching the storage signing code. Hash the
    # decoded object path so a different spelling cannot select a cached copy.
    if (table.contains(withdrawn_files,
        digest.hash_sha256(urldecode(regsuball(req.url.path, "\+", "%2B"))))) {
        error 607 "File withdrawn";
    }
}
