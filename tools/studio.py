"""Talks to the Roblox Studio MCP server that this project already has configured, so source goes over from files
instead of being retyped. Commands: diff | push | drop PATH... | run FILE [Edit|Server|Client]"""
import json, os, subprocess, sys, threading, queue, zlib
ROOT = os.environ.get("SNAP") or os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PLACE = int(os.environ["PLACE_ID"])  # the place to talk to; never a guess

class Client:
    def __init__(self):
        self.p = subprocess.Popen(["cmd.exe", "/c", os.path.expandvars(r"%LOCALAPPDATA%\Roblox\mcp.bat")], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        self.q, self.n = queue.Queue(), 0
        threading.Thread(target=self._read, daemon=True).start()
        self.call("initialize", {"protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "source-sync", "version": "1"}})
        self._send({"jsonrpc": "2.0", "method": "notifications/initialized"})
        found = json.loads(self.tool("list_roblox_studios", {}))["studios"]
        match = [s for s in found if s.get("placeId") == PLACE]
        assert len(match) == 1, f"expected exactly one Studio with place {PLACE}, found {found}"
        self.studio = match[0]
    def _read(self):
        for line in self.p.stdout:
            try: self.q.put(json.loads(line))
            except ValueError: pass
    def _send(self, m):
        self.p.stdin.write((json.dumps(m) + "\n").encode()); self.p.stdin.flush()
    def call(self, method, params, timeout=200):
        self.n += 1; me = self.n
        self._send({"jsonrpc": "2.0", "id": me, "method": method, "params": params})
        while True:
            m = self.q.get(timeout=timeout)
            if m.get("id") == me and ("result" in m or "error" in m):
                if "error" in m: raise RuntimeError(m["error"])
                return m["result"]
    def tool(self, name, args, timeout=200):
        r = self.call("tools/call", {"name": name, "arguments": args}, timeout)
        text = "\n".join(c.get("text", "") for c in r.get("content", []))
        if r.get("isError"): raise RuntimeError(text)
        return text
    def luau(self, code, dm="Edit", timeout=120):
        return self.tool("execute_luau", {"studio_id": self.studio["id"], "datamodel_type": dm, "code": code, "timeout": timeout}, timeout + 30)
    def close(self):
        self.p.stdin.close()
        try: self.p.wait(5)
        except subprocess.TimeoutExpired: self.p.terminate()

SERVICES = {"StarterPlayer/StarterPlayerScripts": "StarterPlayer.StarterPlayerScripts"}
def files():
    out = {}
    src = os.path.join(ROOT, "src")
    for d, _, names in os.walk(src):
        for n in names:
            if not n.endswith(".luau"): continue
            rel = os.path.relpath(os.path.join(d, n), src).replace("\\", "/")
            base, cls = rel[:-5], "ModuleScript"
            if base.endswith(".server"): base, cls = base[:-7], "Script"
            elif base.endswith(".client"): base, cls = base[:-7], "LocalScript"
            out[base.replace("/", ".")] = (cls, open(os.path.join(d, n), encoding="utf-8", newline="").read())
    return out
SUM = '''
local function sum(s) local a, b = 1, 0
	for i = 1, #s, 4096 do for _, c in { string.byte(s, i, math.min(#s, i + 4095)) } do a += c; b += a end; a %= 65521; b %= 65521 end
	return b * 65536 + a end
'''
def remote(c):
    code = SUM + '''
local out = {}
for _, root in { "ReplicatedStorage", "ServerStorage", "ServerScriptService", "StarterPlayer", "StarterGui", "ReplicatedFirst", "Workspace" } do
	for _, s in game:GetService(root):GetDescendants() do
		if s:IsA("LuaSourceContainer") then table.insert(out, { s:GetFullName(), s.ClassName, #s.Source, sum(s.Source) }) end
	end
end
return game:GetService("HttpService"):JSONEncode(out)'''
    text = c.luau(code)
    return {n: (cls, size, s) for n, cls, size, s in json.loads(text[text.index("["):text.rindex("]") + 1])}
def compare(c):
    here, there = files(), remote(c)
    same, new, changed = [], [], []
    for n, (cls, text) in sorted(here.items()):
        b = text.encode()
        if n not in there: new.append(n)
        elif there[n][1:] == (len(b), zlib.adler32(b)) and there[n][0] == cls: same.append(n)
        else: changed.append(n)
    return here, there, same, new, changed, sorted(set(there) - set(here))
def main():
    c = Client()
    try:
        cmd = sys.argv[1]
        if cmd == "run":
            print(c.luau(open(sys.argv[2], encoding="utf-8").read(), sys.argv[3] if len(sys.argv) > 3 else "Edit", int(os.environ.get("LIMIT", "150")))); return
        here, there, same, new, changed, extra = compare(c)
        if cmd == "push":
            assert c.studio["mode"] == "Edit", "stop the playtest first"
            torn = [n for n, (_, text) in here.items() if any(l.startswith(("<<<<<<< ", ">>>>>>> ")) for l in text.splitlines())]
            assert not torn, f"a merge is not finished in {torn}"
            for n in new + changed:
                cls, text = here[n]
                assert "]====]" not in text
                r = c.luau('''local path, class, text = %s, %s, [====[
%s]====]
local parts = string.split(path, ".")
local at = game:GetService(parts[1])
for i = 2, #parts - 1 do
	local nextOne = at:FindFirstChild(parts[i])
	if not nextOne then nextOne = Instance.new("Folder"); nextOne.Name = parts[i]; nextOne.Parent = at end
	at = nextOne
end
local s = at:FindFirstChild(parts[#parts])
assert(not s or s.ClassName == class, "another class is in the way")
if not s then s = Instance.new(class); s.Name = parts[#parts]; s.Source = text; s.Parent = at
else game:GetService("ScriptEditorService"):UpdateSourceAsync(s, function() return text end) end
return "ok"''' % (json.dumps(n), json.dumps(cls), text))
                if "ok" not in r: print(n, r)
            here, there, same, new, changed, extra = compare(c)
        elif cmd == "drop":
            for n in sys.argv[2:]:
                assert n in there and n not in here, f"{n}: still in src, or not in Studio"
                print(n, c.luau('local at = game\nfor _, p in string.split(%s, ".") do at = if at == game then game:GetService(p) else at[p] end\nassert(at:IsA("ModuleScript") and #at:GetChildren() == 0)\nat:Destroy()\nreturn "removed"' % json.dumps(n)))
            here, there, same, new, changed, extra = compare(c)
        print("mode", c.studio["mode"]); print("identical", len(same)); print("new", new); print("changed", changed); print("only in Studio", extra)
    finally:
        c.close()
if __name__ == "__main__": main()
