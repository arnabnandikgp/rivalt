import Venue.Wire
import Venue.CashEntry

/-! Fixed-size schema-7 images for the nine-account path. Occupied cross
withdrawals require the portfolio reader and are outside this entry. -/
namespace Venue.CashWire
open CashAccounts CashEntry Wire

structure Raw where
  account : Account
  signer : Bool
  executable : Bool
  data : Bytes

structure Input where
  context : Context
  balances : Balances
  amount : UInt64
  withdraw : Bool

def key (a : Raw) (i : Nat) : Key := BitVec.ofNat 256 (read a.data i 32)
def byte (a : Raw) (i : Nat) : UInt8 := UInt8.ofNat (read a.data i 1)
def word (a : Raw) (i : Nat) : UInt64 := UInt64.ofNat (read a.data i 8)

def slotClear (m : Raw) (i : Nat) : Bool :=
  let off := 154 + 96 * i
  read m.data (off + 4) 72 == 0 && read m.data (off + 84) 12 == 0

def parseBase (ix : Bytes) (accounts : List Raw) (requireClear : Bool) : Option Input := do
  let [owner, d, m, l, mint, va, v, w, p] := accounts | none
  guard (ix.length == 16)
  let withdrawal := ix.take 8 == [183, 18, 70, 156, 148, 109, 161, 34]
  guard (withdrawal || ix.take 8 == [242, 35, 198, 137, 82, 225, 242, 182])
  guard (d.data.length == 82 && d.data.take 8 == [167, 191, 231, 63, 146, 41, 115, 27])
  guard (m.data.length == 1698 && m.data.take 8 == [152, 17, 142, 195, 80, 196, 161, 48])
  guard (l.data.length == 76 && l.data.take 8 == [127, 58, 92, 88, 165, 5, 130, 155])
  guard (mint.data.length == 82 && byte mint 45 == 1 && byte mint 44 == 6)
  guard (v.data.length == 165 && w.data.length == 165)
  let count := read m.data 150 4
  guard (count ≤ 16)
  if withdrawal && requireClear then
    guard (word m 91 == 0 && word m (154 + count * 96) == 0 &&
      (List.range count).all (slotClear m))
  let ctx : Context := {
    owner := owner.account.key, signed := owner.signer, domain := d.account,
    domainId := UInt16.ofNat (read d.data 10 2), domainBump := byte d 9,
    domainVersion := byte d 8, domainMint := key d 12, domainVault := key d 44,
    margin := m.account, marginId := UInt32.ofNat (read m.data 74 4),
    marginBump := byte m 9, marginVersion := byte m 8, marginOwner := key m 42,
    marginDomain := key m 10, closed := byte m 82, ledger := l.account,
    ledgerBump := byte l 9, ledgerVersion := byte l 8, ledgerDomain := key l 10,
    shard := UInt16.ofNat (read l.data 42 2), mint := mint.account, authority := va.account.key,
    signerBump := byte d 77, vault := ⟨v.account, key v 0, key v 32⟩, vaultBump := byte d 76,
    wallet := ⟨w.account, key w 0, key w 32⟩, tokenProgram := p.account.key, executable := p.executable }
  let funds : Custody.State := ⟨word m 83, word l 44, word l 52, word l 60, word v 64⟩
  return ⟨ctx, ⟨funds, word w 64, word l 68, word m 101⟩, UInt64.ofNat (read ix 8 8), withdrawal⟩

def parse (ix : Bytes) (accounts : List Raw) := parseBase ix accounts true

def movement (e : Movement) : Bytes :=
  [116, 161, 100, 235, 107, 225, 22, 116, e.schema] ++ encode 32 e.domain.toNat ++
  encode 8 e.slot.toNat ++ encode 8 e.sequence.toNat ++ [e.kind] ++
  encode 32 e.owner.toNat ++ encode 32 e.source.toNat ++ encode 32 e.destination.toNat ++
  encode 8 e.amount.toNat ++ encode 8 e.sourceAfter.toNat ++ encode 8 e.destinationAfter.toNat

def transferData (call : Call) : Bytes := [12] ++ encode 8 call.amount.toNat ++ [call.decimals]

def writeLedger (bytes : Bytes) (t : Balances) :=
  write64 (write64 (write64 bytes 44 t.funds.active) 60 t.funds.settlement) 68 t.ledgerSeq

theorem ledgerReadback (bytes : Bytes) (t : Balances) (h : bytes.length = 76) :
    let out := writeLedger bytes t
    out.length = 76 ∧ out.take 44 = bytes.take 44 ∧ read out 44 8 = t.funds.active.toNat ∧
    read out 52 8 = read bytes 52 8 ∧ read out 60 8 = t.funds.settlement.toNat ∧
    read out 68 8 = t.ledgerSeq.toNat := by
  let a := write64 bytes 44 t.funds.active
  let b := write64 a 60 t.funds.settlement
  have ha : a.length = 76 := (length64 _ _ _ (by omega)).trans h
  have hb : b.length = 76 := (length64 _ _ _ (by omega)).trans ha
  have keep (x : Bytes) (off : Nat) (amount : UInt64) (ok : off+8 ≤ x.length)
      (start : 44 ≤ off) : (write64 x off amount).take 44 = x.take 44 := by
    have hp : (write64 x off amount).take off = x.take off :=
      (overwrite x (encode 8 amount.toNat) off (by rw [width]; exact ok)).2.1
    simpa only [List.take_take, Nat.min_eq_left start] using congrArg (List.take 44) hp
  unfold writeLedger
  refine ⟨(length64 b 68 t.ledgerSeq (by omega)).trans hb, ?_, ?_, ?_, ?_, ?_⟩
  · rw [keep b 68 _ (by omega) (by decide), keep a 60 _ (by omega) (by decide),
      keep bytes 44 _ (by omega) (by decide)]
  · rw [disjoint64 b 68 _ (by omega) 44 8 (by decide),
      disjoint64 a 60 _ (by omega) 44 8 (by decide), read_write64 bytes 44 _ (by omega)]
  · rw [disjoint64 b 68 _ (by omega) 52 8 (by decide),
      disjoint64 a 60 _ (by omega) 52 8 (by decide), disjoint64 bytes 44 _ (by omega) 52 8 (by decide)]
  · rw [disjoint64 b 68 _ (by omega) 60 8 (by decide), read_write64 a 60 _ (by omega)]
  · exact read_write64 b 68 t.ledgerSeq (by omega)

def apply (accounts : List Raw) (t : Balances) : List Raw :=
  match accounts with
  | [o,d,m,l,a,b,v,w,p] =>
    [o,d,{m with data := write64 (write64 m.data 83 t.funds.cash) 101 t.marginSeq},
     {l with data := writeLedger l.data t},a,b,
     {v with data := write64 v.data 64 t.funds.vault},
     {w with data := write64 w.data 64 t.wallet},p]
  | _ => accounts

structure Report where
  post : List Raw
  call : Option Call
  log : Option Bytes

def run (r : Runtime) (ix : Bytes) (accounts : List Raw) (host : Call → Response) : Report :=
  match parse ix accounts with
  | none => ⟨accounts, none, none⟩
  | some i =>
    let attempted := check r i.context && (Custody.plan i.balances.funds i.amount i.withdraw).isSome
    let call := if attempted then some (request i.context i.amount i.withdraw) else none
    match execute r i.context i.balances i.amount i.withdraw host with
    | none => ⟨accounts, call, none⟩
    | some (t, slot) =>
      ⟨apply accounts t, call, some (movement (event i.context slot i.amount i.withdraw t))⟩

theorem refused (r : Runtime) (ix : Bytes) (accounts : List Raw) (host : Call → Response)
    (h : (run r ix accounts host).log = none) : (run r ix accounts host).post = accounts := by
  unfold run at *
  split <;> simp_all
  split <;> simp_all

theorem exactSizes (e : Movement) (c : Call) :
    (movement e).length = 178 ∧ (transferData c).length = 10 := by
  simp [movement, transferData, width]

theorem committed {r : Runtime} {ix : Bytes} {accounts : List Raw} {host : Call → Response}
    {i : Input} (parsed : parse ix accounts = some i)
    (spl : (host (request i.context i.amount i.withdraw)).reloaded =
      token i.balances i.amount i.withdraw) :
    (run r ix accounts host).log.isSome = true ↔
      authorized r i.context ∧ ∃ t slot, effects i.balances t i.amount i.withdraw ∧
        (host (request i.context i.amount i.withdraw)).clock = some slot := by
  simp only [run, parsed]
  cases he : execute r i.context i.balances i.amount i.withdraw host with
  | none =>
    simp only [Option.isSome_none, Bool.false_eq_true, false_iff]
    rintro ⟨auth, t, slot, hf, hs⟩
    have h := (execute_iff (r := r) spl).mpr ⟨auth, hf, hs⟩
    rw [he] at h
    contradiction
  | some pair =>
    obtain ⟨t, slot⟩ := pair
    obtain ⟨auth, hf, hs⟩ := (execute_iff spl).mp he
    exact iff_of_true rfl ⟨auth, t, slot, hf, hs⟩

theorem outputs {r : Runtime} {ix : Bytes} {accounts : List Raw} {host : Call → Response}
    {i : Input} {t : Balances} {slot : UInt64} (parsed : parse ix accounts = some i)
    (ok : execute r i.context i.balances i.amount i.withdraw host = some (t, slot)) :
    run r ix accounts host =
      ⟨apply accounts t, some (request i.context i.amount i.withdraw),
        some (movement (event i.context slot i.amount i.withdraw t))⟩ := by
  simp only [run, parsed, ok]
  unfold execute at ok
  split at ok
  · rename_i hc
    obtain ⟨a, b, d, _⟩ := finish_iff.mp ok
    have hp := Custody.plan_iff.mpr ⟨a,b,d⟩
    simp [hc, hp]
  · contradiction

end Venue.CashWire
