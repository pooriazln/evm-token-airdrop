import { StandardMerkleTree } from "@openzeppelin/merkle-tree";
import { writeFileSync } from "node:fs";

// [recipient, amount in wei as a decimal string]
const values = [
  ["0x70997970C51812dc3A010C7d01b50e0d17dc79C8", "100000000000000000000"],
  ["0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC", "50000000000000000000"],
];

const tree = StandardMerkleTree.of(values, ["address", "uint256"]);

const out = { root: tree.root, claims: {} };
for (const [i, v] of tree.entries()) {
  out.claims[v[0]] = { amount: v[1], proof: tree.getProof(i) };
}

writeFileSync(new URL("./tree.json", import.meta.url), JSON.stringify(out, null, 2));
console.log("Merkle root:", tree.root);
console.log("Wrote script/merkle/tree.json");
