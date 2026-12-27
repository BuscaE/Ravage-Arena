"""Runs the session with several real clients (UnitTest/Multiplayer) in Studio and prints its report.
    tools/multiplayer.py [slow] [rides,fight,join,leave,cheat,traffic,leaps] [clients]
    tools/multiplayer.py match [slow] [run,shop,duel,left,bare,dressed,edge,free,gone] [clients]    whole matches between players (UnitTest/MatchSession)
slow: over a simulated mobile line. That setting belongs to the user's Studio and outlives it, so it is read before and put
back afterwards by a call of its own, whatever became of the session."""
import json, sys
from studio import Client
KEYS = ["InboundNetworkMinDelayMs", "OutboundNetworkMinDelayMs", "InboundNetworkJitterMs", "OutboundNetworkJitterMs", "InboundNetworkLossPercent", "OutboundNetworkLossPercent"]
SLOW = [45, 55, 20, 30, 0.4, 0.5]
LIMIT = 810  # seconds; a session ends itself after 480, one of matches after 750

def line(values=None):
    c = Client()  # a new one: the old may have died with the session
    try:
        change = "" if values is None else "".join(f"n.{k} = {v}\n" for k, v in zip(KEYS, values))
        text = c.luau("local n: any = settings().Network\n" + change + "return game:GetService('HttpService'):JSONEncode({" + ", ".join(f"n.{k}" for k in KEYS) + "})")
        return json.loads(text[text.index("["):text.rindex("]") + 1])
    finally:
        c.close()

def main():
    args = sys.argv[1:]
    slow = "slow" in args
    match = "match" in args
    rest = [a for a in args if a not in ("slow", "match")]
    clients = next((int(a) for a in rest if a.isdigit()), 2)
    phases = next((a.split(",") for a in rest if not a.isdigit()), None)
    options = f"combat = true, clients = {clients}, seconds = 15" + (", match = true" if match else "") + ("" if phases is None else f", {'parts' if match else 'phases'} = {{ " + ", ".join(json.dumps(p) for p in phases) + " }")
    before = line()
    print("line before", before)
    try:
        if slow: print("line now", line(SLOW))
        c = Client()
        try: print(c.luau(f'return game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync({clients}, {{ {options} }})', "Edit", LIMIT))
        finally: c.close()
    finally:
        after = line(before)
        print("line after", after)
        assert after == before, "the simulated line is still on"
main()
