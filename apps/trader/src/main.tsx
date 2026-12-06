import React, { useEffect, useState } from "react";
import { createRoot } from "react-dom/client";
import { DemoTrader } from "@rivalt/local-demo";
import type { Market } from "@rivalt/local-demo/chain";
import "./styles.css";

type Balances = Awaited<ReturnType<DemoTrader["balances"]>>;
const natural = (s: string) => {
  if (!/^\d+$/.test(s)) throw Error("Enter whole nonnegative units");
  return BigInt(s);
};
function Venue() {
  const [client, setClient] = useState<DemoTrader>(),
    [id, setId] = useState(0),
    [balances, setBalances] = useState<Balances>();
  const [policy, setPolicy] = useState<"best" | "explicit" | "bestOfMenu">(
    "best",
  );
  const [gross, setGross] = useState("100");
  const [amount, setAmount] = useState("1000"),
    [lots, setLots] = useState("1"),
    [limit, setLimit] = useState("103"),
    [fee, setFee] = useState("1");
  const [status, setStatus] = useState("Connecting to local clearing"),
    [signature, setSignature] = useState(""),
    [busy, setBusy] = useState(false);
  const [review, setReview] = useState<{
    lines: string[];
    resolve: (approved: boolean) => void;
  }>();
  const market = client?.venue.markets[id];
  useEffect(() => {
    DemoTrader.connect()
      .then((c) => {
        setClient(c);
        setStatus(c.pending ? "Check the pending transaction" : "Ready");
        setSignature(
          sessionStorage.getItem("rivalt/demo/receipt/" + c.venue.genesis) ??
            "",
        );
      })
      .catch((e) => setStatus(e.message));
  }, []);
  useEffect(() => {
    if (!client || !market) return;
    let active = true;
    const refresh = () =>
      client
        .balances(market)
        .then((b) => {
          if (active) setBalances(b);
        })
        .catch((e) => {
          if (active) setStatus(e.message);
        });
    setBalances(undefined);
    void refresh();
    const timer = setInterval(refresh, 3000);
    return () => {
      active = false;
      clearInterval(timer);
    };
  }, [client, market]);
  async function act(
    callback: (
      c: DemoTrader,
      m: Market,
      signed: (s: string) => void,
    ) => Promise<string>,
  ) {
    if (!client || !market || busy) return;
    setBusy(true);
    setStatus("Waiting for confirmation");
    const signed = (s: string) => {
      setSignature(s);
      sessionStorage.setItem("rivalt/demo/receipt/" + client.venue.genesis, s);
    };
    try {
      signed(await callback(client, market, signed));
      setBalances(await client.balances(market));
      setStatus("Confirmed");
    } catch (e) {
      setStatus(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  }
  const disabled = busy || !balances || Boolean(client?.pending);
  return (
    <main>
      <header>
        <div>
          <h1>Rivalt</h1>
          <p>Local perpetuals · Test collateral</p>
        </div>
        <label>
          Market
          <select
            aria-label="Market"
            value={id}
            disabled={busy}
            onChange={(e) => {
              const n = Number(e.target.value);
              setId(n);
              setLimit(n ? "63" : "103");
            }}
          >
            {client?.venue.markets.map((m) => (
              <option value={m.id} key={m.id}>
                {m.symbol}
              </option>
            ))}
          </select>
        </label>
      </header>
      <section>
        <h2>{market?.symbol ?? "Market"} position</h2>
        <dl>
          <dt>Wallet collateral</dt>
          <dd>{balances?.wallet.toString() ?? "—"} atoms</dd>
          <dt>Margin cash</dt>
          <dd>{balances?.margin.toString() ?? "—"} atoms</dd>
          <dt>Isolated cash</dt>
          <dd>{balances?.cash.toString() ?? "—"} atoms</dd>
          <dt>Position</dt>
          <dd>{balances?.lots.toString() ?? "—"} lots</dd>
          <dt>Mark</dt>
          <dd>
            {balances ? String(balances.mark / 1_000_000n) : "—"} atoms per lot
          </dd>
        </dl>
        <button disabled={disabled} onClick={() => void act((c) => c.fund())}>
          Get test funds
        </button>
        <label>
          Collateral atoms
          <input
            value={amount}
            onChange={(e) => setAmount(e.target.value)}
            inputMode="numeric"
          />
        </label>
        <button
          disabled={disabled}
          onClick={() =>
            void act((c, m, s) => c.deposit(m, natural(amount), s))
          }
        >
          Deposit
        </button>
        <button
          disabled={disabled}
          onClick={() =>
            void act((c, m, s) => c.withdraw(m, natural(amount), s))
          }
        >
          Withdraw
        </button>
      </section>
      <section>
        <h2>Market order</h2>
        <label>
          Base lots
          <input
            value={lots}
            onChange={(e) => setLots(e.target.value)}
            inputMode="numeric"
          />
        </label>
        <label>
          All-in limit, atoms
          <input
            value={limit}
            onChange={(e) => setLimit(e.target.value)}
            inputMode="numeric"
          />
        </label>
        <p>Maximum total cost for a buy. Minimum total proceeds for a sell.</p>
        <label>
          Maximum fee, atoms
          <input
            value={fee}
            onChange={(e) => setFee(e.target.value)}
            inputMode="numeric"
          />
        </label>
        {client?.venue.schema === 7 && (
          <label>
            Execution policy
            <select
              value={policy}
              onChange={(e) => setPolicy(e.target.value as typeof policy)}
            >
              <option value="best">
                Best among nominated canonical makers
              </option>
              <option value="explicit">Exact maker split</option>
              <option value="bestOfMenu">
                Best of the signed allocation menu
              </option>
            </select>
          </label>
        )}
        {client?.venue.schema === 7 && policy === "bestOfMenu" && (
          <label>
            Gross limit, atoms
            <input
              value={gross}
              onChange={(e) => setGross(e.target.value)}
              inputMode="numeric"
            />
          </label>
        )}
        {(["Buy", "Sell", "Close position"] as const).map((action) => (
          <button
            key={action}
            disabled={
              disabled || (action === "Close position" && !balances?.lots)
            }
            onClick={() =>
              void act(async (c, m, s) => {
                const q = (await c.balances(m)).lots;
                if (action === "Close position" && !q)
                  throw Error("Position is flat");
                return c.trade(
                  m,
                  action === "Buy" || (action === "Close position" && q < 0n),
                  action === "Close position"
                    ? q < 0n
                      ? -q
                      : q
                    : natural(lots),
                  natural(limit),
                  natural(fee),
                  s,
                  policy,
                  policy === "bestOfMenu" ? natural(gross) : natural(limit),
                  (lines) =>
                    new Promise((resolve) => setReview({ lines, resolve })),
                );
              })
            }
          >
            {action}
          </button>
        ))}
      </section>
      {review && (
        <section role="dialog" aria-label="Review market order">
          <h2>Review market order</h2>
          {review.lines.map((line) => (
            <p key={line}>{line}</p>
          ))}
          <button
            onClick={() => {
              review.resolve(true);
              setReview(undefined);
            }}
          >
            Sign order
          </button>
          <button
            onClick={() => {
              review.resolve(false);
              setReview(undefined);
            }}
          >
            Cancel
          </button>
        </section>
      )}
      <footer>
        <p role="status">{status}</p>
        {client?.pending && !busy && (
          <button onClick={() => void act((c) => c.resume())}>
            Check pending transaction
          </button>
        )}
        {signature && (
          <p>
            Last signature <code>{signature}</code>
          </p>
        )}
        {client && (
          <p>
            Local wallet <code>{client.owner.address}</code>
          </p>
        )}
      </footer>
    </main>
  );
}
createRoot(document.getElementById("root")!).render(<Venue />);
