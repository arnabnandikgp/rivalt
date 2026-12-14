import { deploy } from "./bank.js";
const name = process.argv[2];
if (!["liquidity-vault", "trading-vault"].includes(name))
  throw Error("Choose a reference vault");
await deploy(`.local/ol/bin/${name}.so`, process.env.OL_PROGRAM_ROLE ?? name);
