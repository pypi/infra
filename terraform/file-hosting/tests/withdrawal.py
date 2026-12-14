# SPDX-License-Identifier: Apache-2.0
"""Exercise the actual Fastly snippets offline with falco v2.3.0."""

from hashlib import sha256
from pathlib import Path
from subprocess import run
from tempfile import TemporaryDirectory

root = Path(__file__).resolve().parents[1] / "vcl"
path = "/packages/aa/bb/" + "c" * 60 + "/sample-1.0+build-py3-none-any.whl"
keys = [sha256(p.encode()).hexdigest() for p in (path, path + ".metadata")]

# Reproduce the slots used by the Terraform service. Nothing reaches an origin.
main = (root / "files.vcl").read_text()
assert main.index("set req.url = req.url.path;") < main.index("#FASTLY recv")
assert main.index("#FASTLY recv") < main.index("return(lookup);")
assert main.index("#FASTLY error") < main.index(
    "return(deliver_stale);", main.index("#FASTLY error")
)
recv = (root / "withdrawal.recv.vcl").read_text()
error = (root / "withdrawal.error.vcl").read_text()
vcl = f"""
table withdrawn_files {{
    "{keys[0]}": "1",
    "{keys[1]}": "1"
}}
sub vcl_recv {{
    set req.url = req.url.path;
    #FASTLY recv
    {recv}
    return(lookup);
}}
sub vcl_error {{
    #FASTLY error
    {error}
    return(deliver);
}}
"""
tests = """
// @scope: error
sub test_gone {
    set obj.status = 607;
    testing.call_subroutine("vcl_error");
    assert.equal(obj.status, 410);
    assert.equal(obj.http.Cache-Control, "no-store");
    assert.equal(obj.http.X-PyPI-Withdrawn, "1");
    assert.equal(testing.synthetic_body, "Gone.");
}
"""
for name, method, url, denied in [
    ("distribution", "GET", path, True),
    ("metadata", "HEAD", path + ".metadata", True),
    ("encoded_plus", "GET", path.replace("+", "%2B"), True),
    ("encoded_plus_lower", "HEAD", path.replace("+", "%2b"), True),
    ("metadata_query", "GET", path + ".metadata?download", True),
    ("encoded_letter", "GET", path.replace("sample", "%73ample"), True),
    ("query", "GET", path + "?version=1", True),
    ("range", "GET", path, True),
    ("conditional", "GET", path, True),
    ("purge", "FASTLYPURGE", path, False),
    ("preflight", "OPTIONS", path, False),
    ("replacement", "GET", path.replace("1.0", "1.1"), False),
    ("another_digest", "GET", path.replace("/aa/", "/bb/"), False),
    ("other_sidecar", "GET", path + ".asc", False),
]:
    check = (
        'assert.error(607, "File withdrawn");' if denied else "assert.state(lookup);"
    )
    extra = 'set req.http.Range = "bytes=0-0";' if name == "range" else ""
    if name == "conditional":
        extra = 'set req.http.If-None-Match = "*";'
    tests += f"""
// @scope: recv
sub test_{name} {{
    set req.request = "{method}";
    set req.url = "{url}";
    {extra}
    testing.call_subroutine("vcl_recv");
    {check}
}}
"""
with TemporaryDirectory() as work:
    directory = Path(work)
    (directory / "main.vcl").write_text(vcl)
    (directory / "withdrawal.test.vcl").write_text(tests)
    for command in ("lint", "test"):
        run(["falco", command, "-v", "-I", ".", "main.vcl"], cwd=work, check=True)
