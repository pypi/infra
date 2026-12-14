# Do not fall through to origin retries or stale delivery.
if (obj.status == 607) {
    set obj.status = 410;
    set obj.response = "Gone";
    set obj.http.Cache-Control = "no-store";
    set obj.http.Content-Type = "text/plain; charset=UTF-8";
    set obj.http.X-PyPI-Withdrawn = "1";
    synthetic {"Gone."};
    return(deliver);
}
