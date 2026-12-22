import json, random, sys
random.seed(7)
sizes = [6000, 2000, 2000, 2000] + [100] * 40
nodes, edges, communities = [], [], {}
def nid(c, i): return f"n{c}_{i}"
for c, size in enumerate(sizes):
    ids = []
    for i in range(size):
        label = f"fn_{c}_{i}"
        if i % 50 == 0: label = f"auth token handler {c}-{i}"
        elif i % 70 == 0: label = f"spec test {c}-{i}"
        n = nid(c, i)
        if c == 1 and i == 0: n, label = "mod_Auth", "mod_Auth"
        ids.append(n)
        nodes.append({"id": n, "label": label, "file_type": "code" if i % 9 else "doc",
                      "source_file": f"src/c{c}/f{i // 20}.hs", "line_start": i, "line_end": i + 3,
                      "signature": None, "community_id": c, "kind": "Function", "degree": None,
                      "is_bridge": None, "extra": None})
    communities[str(c)] = ids
    for i in range(1, size):
        edges.append((ids[i - 1], ids[i], "calls"))
    for _ in range(size):
        a, b = random.sample(ids, 2)
        edges.append((a, b, "references"))
    for i in range(1, min(size, 400)):  # hubs: the first node links many
        edges.append((ids[0], ids[i], "contains"))
allids = [n["id"] for n in nodes]
for _ in range(400):
    a, b = random.sample(allids, 2)
    edges.append((a, b, "imports"))
seen, out = set(), []
for k, (s, t, r) in enumerate(edges):
    if (s, t) in seen or s == t: continue
    seen.add((s, t))
    out.append({"id": f"e{k}", "source": s, "target": t, "relation": r, "weight": 1.0, "confidence": 1.0})
g = {"nodes": nodes, "edges": out, "communities": communities, "cohesion": {},
     "god_nodes": [], "community_labels": {str(c): f"Community {c}" for c in range(len(sizes))}}
json.dump(g, open(sys.argv[1], "w"))
print(len(nodes), "nodes", len(out), "edges", len(sizes), "communities")
