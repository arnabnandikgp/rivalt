import Venue.RiskWire

/-! Account walk for an occupied cross withdrawal. The original bank remains
available until the portfolio, token call and both sequence increments succeed. -/
namespace Venue.Cross
open Wire CashAccounts CashEntry CashWire RiskWire Portfolio

def enc (width : Nat) (n : Int) := encode width (n % (256^width)).toNat

def updateSlot (m : Raw) (i : Nat) (l : Rivalt.Risk.Leg) : Raw :=
  {m with data := put m.data (154 + 96*i + 28) (enc 16 l.checkpoint ++ enc 16 l.trading ++ enc 16 l.funding)}

def collectionLog (domain account : Key) (x : Row) (y : Collection) (seq : UInt64) (pool dust : Nat) :=
  [176,77,24,187,13,42,218,229,7] ++ encode 32 domain.toNat ++ encode 4 x.market.toNat ++
  encode 32 account.toNat ++ encode 8 seq.toNat ++ enc 8 y.atoms ++ enc 8 x.leg.q ++
  enc 16 x.leg.basis ++ enc 16 x.leg.trading ++ enc 16 x.leg.funding ++ enc 16 x.leg.checkpoint ++
  enc 16 y.position.checkpoint ++ enc 16 y.pool ++ enc 16 y.dust ++ encode 16 pool ++ encode 16 dust

structure Stage where
  margin : Raw
  remaining : List Raw
  used : List Key
  logs : List Bytes

def credit (r : Runtime) (domain account : Key) (st : Stage) (keys : Keys) (x : Row)
    (y : Collection) : Option Stage := do
  let used := keys.state :: keys.risk :: st.used
  if y.pool == 0 then return { st with used }
  let shard ← lookup st.remaining keys.settlement
  guard (shard.account.writable && schema r shard 88 [26,72,44,58,203,99,183,81])
  guard (key shard 10 == domain && read shard.data 42 4 == x.market.toNat &&
    read shard.data 46 2 == 0)
  let pool := read shard.data 48 16 + y.pool.toNat
  let dust := read shard.data 64 16 + y.dust.toNat
  guard (pool < 2^128 && dust < 2^128)
  let seq ← Transfer.next (word shard 80)
  let data := put shard.data 48 (encode 16 pool ++ encode 16 dust ++ encode 8 seq.toNat)
  let remaining := st.remaining.map fun a =>
    if a.account.key == keys.settlement then {a with data} else a
  return {st with
    remaining
    used := keys.settlement :: used
    logs := st.logs ++ [collectionLog domain account x y seq pool dust]}

def accountSet (xs : List Raw) (used : List Key) : Bool :=
  decide (xs.map (·.account.key)).Nodup &&
  xs.all (fun x => used.contains x.account.key) &&
  used.all (fun k => (xs.map (·.account.key)).contains k)

theorem exactSet (xs : List Raw) (used : List Key) :
    accountSet xs used = true ↔
      (xs.map (·.account.key)).Nodup ∧
      ∀ k, k ∈ used ↔ ∃ a ∈ xs, a.account.key = k := by
  simp only [accountSet, Bool.and_eq_true, decide_eq_true_eq, List.all_eq_true,
    List.contains_iff_mem, List.mem_map]
  grind

def inputs (r : Runtime) (dir : Directory) (now : Clock) (c : Context)
    (m : Raw) (xs : List Raw) (idx : Nat) : Option Row := do
  let mid := marketAt m idx
  let keys ← dir c.domainId mid
  load r now c.domain.key xs keys mid (readLeg m idx)

/-- Collecting a debt changes the allocation within this vault. It does
not move tokens or change the posted fee balance. -/
def collect (s : Balances) (available : Int) : Option Balances := do
  let f := s.funds
  guard (Custody.backed f && 0 ≤ available && available ≤ (f.cash.toNat : Int))
  let n := f.cash - UInt64.ofNat available.toNat
  return { s with funds := { f with
    cash := UInt64.ofNat available.toNat
    active := f.active - n, settlement := f.settlement + n } }

def prepare (r : Runtime) (dir : Directory) (now : Clock) (i : Input)
    (m : Raw) (xs : List Raw) : Option (Balances × Stage) := do
  let c := i.context
  let count := read m.data 150 4
  guard (check r c && i.withdraw && byte m 78 == 1 && byte m 79 == 0 &&
    count ≤ 16 && word m (154+96*count) == 0 && xs.length ≤ 64)
  let rows ← (List.range count).mapM (inputs r dir now c m xs)
  let (available, cs) ← plan i.balances.funds.cash.toNat (word m 91).toNat i.amount.toNat rows
  let balances ← collect i.balances available
  guard (cs.length == count)
  let mut st : Stage := ⟨m, xs, [], []⟩
  for (idx, x, y) in (rows.zip cs).zipIdx.map (fun e => (e.2, e.1.1, e.1.2)) do
    let keys ← dir c.domainId x.market
    st ← credit r c.domain.key c.margin.key st keys x y
    st := {st with margin := updateSlot st.margin idx y.position}
  guard (accountSet xs st.used)
  return (balances, st)

structure Result where
  post : List Raw
  call : Option Call
  events : List Bytes

def run (r : Runtime) (dir : Directory) (now : Clock) (ix : Bytes) (accounts : List Raw)
    (host : Balances → Call → Response) : Result := Id.run do
  let failed : Result := ⟨accounts, none, []⟩
  let base := accounts.take 9
  let some i := parseBase ix base false | return failed
  let some m := base[2]? | return failed
  let some (s, st) := prepare r dir now i m (accounts.drop 9) | return failed
  let c := i.context
  let n := i.amount
  let call := if (Custody.plan s.funds n true).isSome then some (request c n true) else none
  let some (t, slot) := execute r c s n true (host s) | return {failed with call}
  return ⟨CashWire.apply (base.set 2 st.margin) t ++ st.remaining, call,
    st.logs ++ [movement (event c slot n true t)]⟩

theorem collection_exact {s t : Balances} {available : Int} (h : collect s available = some t) :
    (t.funds.cash.toNat : Int) = available ∧ t.funds.fees = s.funds.fees ∧
    t.wallet = s.wallet ∧ t.funds.vault = s.funds.vault ∧
    t.funds.active.toNat + t.funds.settlement.toNat =
      s.funds.active.toNat + s.funds.settlement.toNat ∧
    t.funds.active.toNat - t.funds.cash.toNat = s.funds.active.toNat - s.funds.cash.toNat ∧
    Custody.backed t.funds = true := by
  simp [collect, guard, Option.bind_eq_some_iff] at h
  obtain ⟨⟨hb,h0,hc⟩, rfl⟩ := h
  have hs := (Custody.backed_iff _).mp hb
  rw [Custody.backed_iff]
  simp only [Rivalt.Cash.ready, Custody.project, Rivalt.Cash.cap, Rivalt.Cash.max64,
    Rivalt.Pilot.cap, Rivalt.Pilot.max64, true_and] at *
  have he : (UInt64.ofNat available.toNat).toNat = available.toNat := by
    rw [UInt64.toNat_ofNat', Nat.mod_eq_of_lt (by omega)]
  have hd : UInt64.ofNat available.toNat ≤ s.funds.cash := UInt64.le_iff_toNat_le.mpr (by omega)
  have hn := UInt64.toNat_sub_of_le _ _ hd
  have ha : s.funds.cash - UInt64.ofNat available.toNat ≤ s.funds.active :=
    UInt64.le_iff_toNat_le.mpr (by omega)
  simp only [UInt64.toNat_sub_of_le _ _ ha, UInt64.toNat_add, hn, he]
  rw [Nat.mod_eq_of_lt (by omega : s.funds.settlement.toNat +
    (s.funds.cash.toNat - available.toNat) < 2^64)]
  omega

theorem rollback (r : Runtime) (dir : Directory) (now : Clock) (ix : Bytes)
    (accounts : List Raw) (host : Balances → Call → Response)
    (h : (run r dir now ix accounts host).events = []) :
    (run r dir now ix accounts host).post = accounts := by
  simp only [run, Id.run, pure] at *
  split <;> simp_all
  split <;> simp_all
  split <;> simp_all
  split <;> simp_all

theorem exactLogSize (c : Context) (x : Row) (y : Collection) (seq : UInt64) (pool dust : Nat) :
    (collectionLog c.domain.key c.margin.key x y seq pool dust).length = 245 := by
  simp [collectionLog, enc, width]

theorem prepared {r : Runtime} {dir : Directory} {now : Clock} {i : Input} {m : Raw}
    {xs : List Raw} {s : Balances} {st : Stage} (h : prepare r dir now i m xs = some (s, st)) :
    authorized r i.context ∧ i.withdraw ∧ accountSet xs st.used ∧
    ∃ rows, (List.range (read m.data 150 4)).mapM (inputs r dir now i.context m xs) = some rows ∧
      rows.Pairwise (fun a b => a.market < b.market) ∧ rows.length ≤ 16 ∧
      (word m 91).toNat + i.amount.toNat ≤ s.funds.cash.toNat ∧
      initial rows * unit ≤ ((s.funds.cash.toNat : Int) - i.amount.toNat) * unit +
        (claims rows).sum ∧
      s.funds.cash.toNat + Rivalt.Cash.atoms (debt rows) = (i.balances.funds.cash.toNat : Int) := by
  simp [prepare, Option.bind_eq_some_iff, guard, Prod.exists] at h
  obtain ⟨hc, rows, hr, available, cs, hp, b, hb, _, st', _, hs, rfl, rfl⟩ := h
  have he := (collection_exact hb).1
  obtain ⟨_,_,_,hl,ho,_,_,ha,_⟩ := admission.mp hp
  have hf := funded hp
  refine ⟨(check_iff _ _).mp (by grind), by grind, hs, rows, hr, ho, hl, by omega, ?_, by omega⟩
  rw [he]
  exact hf.2.1

theorem enumeration {α : Type} {f : Nat → Option α} {indices : List Nat} {out : List α}
    (h : indices.mapM f = some out) :
    out.length = indices.length ∧ ∀ i : Nat, out[i]? = indices[i]?.bind f := by
  induction indices generalizing out with
  | nil =>
    simp at h
    subst out
    simp
  | cons a l ih =>
    simp only [List.mapM_cons] at h
    simp [Option.bind_eq_some_iff] at h
    obtain ⟨x,hx,t,ht,rfl⟩ := h
    have hi := ih ht
    constructor
    · simp [hi.1]
    · intro i
      cases i <;> simp [hx, hi.2]

theorem complete {r : Runtime} {dir : Directory} {now : Clock} {c : Context}
    {m : Raw} {xs : List Raw} {rows : List Row}
    (h : (List.range (read m.data 150 4)).mapM (inputs r dir now c m xs) = some rows) :
    rows.length = read m.data 150 4 ∧ ∀ idx, idx < read m.data 150 4 →
      ∃ x keys, rows[idx]? = some x ∧ dir c.domainId (marketAt m idx) = some keys ∧
        x.market = marketAt m idx ∧ x.leg = readLeg m idx ∧
        load r now c.domain.key xs keys (marketAt m idx) (readLeg m idx) = some x := by
  have hi := enumeration h
  have hn := hi.1.trans List.length_range
  refine ⟨hn, ?_⟩
  intro idx bound
  let x := rows[idx]'(by omega)
  have hx : rows[idx]? = some x := List.getElem?_eq_some_iff.mpr ⟨by omega, rfl⟩
  have hh := hi.2 idx
  rw [hx, List.getElem?_range bound, Option.bind_some] at hh
  have hh' := hh.symm
  simp [inputs, Option.bind_eq_some_iff] at hh'
  obtain ⟨keys, hk, hl⟩ := hh'
  exact ⟨x, keys, hx, hk, (loaded hl).1, (loaded hl).2.1, hl⟩

/-- Top-level selection uses the serialized margin, including the variable
offset of the session word. Clear withdrawals and deposits reject extra keys. -/
def dispatch (r : Runtime) (dir : Directory) (now : Clock) (ix : Bytes) (accounts : List Raw)
    (host : Balances → Call → Response) : Result :=
  match CashWire.parse ix (accounts.take 9) with
  | some i =>
    let out := CashWire.run r ix accounts (host i.balances)
    ⟨out.post, out.call, out.log.toList⟩
  | none => run r dir now ix accounts host

theorem noPartialCommit (r : Runtime) (dir : Directory) (now : Clock) (ix : Bytes)
    (accounts : List Raw) (host : Balances → Call → Response)
    (h : (dispatch r dir now ix accounts host).events = []) :
    (dispatch r dir now ix accounts host).post = accounts := by
  unfold dispatch at *
  split
  · rename_i i hi
    simp only [hi, Option.toList_eq_nil_iff] at h
    exact CashWire.refused _ _ _ _ h
  · rename_i hi
    simp only [hi] at h
    exact rollback _ _ _ _ _ _ h

theorem successful {r : Runtime} {dir : Directory} {now : Clock} {ix : Bytes}
    {accounts : List Raw} {host : Balances → Call → Response}
    (h : (run r dir now ix accounts host).events ≠ []) :
    let base := accounts.take 9
    ∃ i m s st t slot,
      parseBase ix base false = some i ∧ base[2]? = some m ∧
      prepare r dir now i m (accounts.drop 9) = some (s, st) ∧
      execute r i.context s i.amount true (host s) = some (t, slot) ∧
      (run r dir now ix accounts host).post = CashWire.apply (base.set 2 st.margin) t ++ st.remaining ∧
      (run r dir now ix accounts host).events =
        st.logs ++ [movement (event i.context slot i.amount true t)] := by
  simp only [run, Id.run, pure] at *
  split
  · rename_i i hi
    split
    · rename_i m hm
      split
      · rename_i s st hs
        split
        · rename_i t slot ht
          exact ⟨i,m,s,st,t,slot,hi,hm,hs,ht,rfl,rfl⟩
        · grind
      · grind
    · grind
  · grind

end Venue.Cross
