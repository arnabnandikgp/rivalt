import ReleaseSettle
import CashRoute
import ObserveRiskRoute

namespace Program.ReleaseRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open ReleaseSettle Owner

/-! Keep the serialized account prefix and the remaining account count
separate. No equality of the two mutable balances is presumed. -/
structure Slots where
  owner : Ptr
  d : Ptr
  margin : Ptr
  pos : Ptr
  layout : Ptr
  record : Ptr
  ledger : Ptr
  pid : Ptr

def slots (i : Ptr) (xs : List SerializedAccSpec) : Slots :=
  ⟨accPtr i xs 0,accPtr i xs 1,accPtr i xs 2,accPtr i xs 3,accPtr i xs 4,
    accPtr i xs 5,accPtr i xs 6,OwnerPair.program i xs 16⟩

def request (ix : Bytes) :=
  ix.length = 16 ∧ ix.take 8 = [249,107,76,14,37,168,161,101]

def inspect (b : Slots) : SolanaM Unit := do
  requireNonDup b.owner
  requireSigner b.owner
  Create.domainRecord b.d b.pid
  Owner.requireMargin b.owner b.margin b.pid 6006
  requireKeyEq (AccountView.dataPtr b.margin+10) (AccountView.keyPtr b.d)
  Owner.requirePosition b.margin b.pos b.pid
  Release.records b.pos b.layout b.record b.d b.pid
  Cash.ledgerRecord b.ledger b.d b.pid

def start (b : Slots) (count : Ptr) : SolanaM Ptr := do
  inspect b
  let ctx ← stackAlloc 432
  storeU64 ctx 0 b.pid
  storeU64 ctx 8 b.d
  storeU64 ctx 16 (AccountView.keyPtr b.pos)
  Collect.start ctx (← AccountView.nextCursor b.ledger) (count-7)
  return ctx

def tail (b : Slots) (ctx n left right : Ptr) : SolanaM Unit := do
  let p := AccountView.dataPtr b.pos
  let r := AccountView.dataPtr b.record
  let l := AccountView.dataPtr b.ledger
  let m := AccountView.dataPtr b.margin
  Collect.applyRow ctx (p+53) (ctx+160) l
  Collect.finish ctx
  Tick.migrate ctx (AccountView.dataPtr b.layout) r
  Owner.bump r 108
  Release.changed ctx r
  storeU64 p 45 left
  storeU64 m 83 right
  Owner.bump m 101
  if (← loadU64 ctx 144) != 0 then Owner.bump l 68
  Owner.emit b.margin b.pos b.margin n 2

def pay (b : Slots) (ctx : Ptr) :=
  move ctx (AccountView.dataPtr b.pos) (AccountView.dataPtr b.record)
    (AccountView.dataPtr b.layout) (AccountView.dataPtr b.margin)

def execute (b : Slots) (n count : Ptr) : SolanaM Unit := do
  let ctx ← start b count
  let balances ← pay b ctx n
  tail b ctx n balances.1 balances.2

theorem setup (b : Slots) (count : Ptr) (k : Ptr → SolanaM Unit) :
    (start b count >>= k) = (do
      requireNonDup b.owner
      requireSigner b.owner
      Create.domainRecord b.d b.pid
      Owner.requireMargin b.owner b.margin b.pid 6006
      requireKeyEq (AccountView.dataPtr b.margin+10) (AccountView.keyPtr b.d)
      Owner.requirePosition b.margin b.pos b.pid
      Release.records b.pos b.layout b.record b.d b.pid
      Cash.ledgerRecord b.ledger b.d b.pid
      let ctx ← stackAlloc 432
      storeU64 ctx 0 b.pid
      storeU64 ctx 8 b.d
      storeU64 ctx 16 (AccountView.keyPtr b.pos)
      Collect.start ctx (← AccountView.nextCursor b.ledger) (count-7)
      k ctx : SolanaM Unit) := by
  simp only [start,inspect,GovernRole.assoc,CreateInvoke.pureBind]

theorem paid (b : Slots) (ctx n : Ptr) (k : Ptr × Ptr → SolanaM Unit) :
    (pay b ctx n >>= k) = (do
      let left ← Release.settle ctx (AccountView.dataPtr b.pos) (AccountView.dataPtr b.record)
        (AccountView.dataPtr b.layout) n
      let dest ← loadU64 (AccountView.dataPtr b.margin) 83
      SolanaM.require (dest ≤ 1000000000000000-n) 6009
      k (left,dest+n) : SolanaM Unit) := by
  simp only [pay,ReleaseSettle.move,GovernRole.assoc,CreateInvoke.pureBind]

theorem route {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {ix : Bytes}
    (hv : ValidSerializedInput s i xs 16) (count : 7 ≤ xs.length ∧ xs.length ≤ 71)
    (req : request ix) (im : BytesAt s (OwnerPair.message i xs) ix) :
    Release.entry i s = execute (slots i xs) (CashDecoded.amount ix) (UInt64.ofNat xs.length) s := by
  have num : LeanSVM.Input.numAccounts i s = .ok (UInt64.ofNat xs.length) s := by
    simp only [LeanSVM.Input.numAccounts,rawLoadU64,hv.numAccsEq]
  have bound : (decide (7 ≤ UInt64.ofNat xs.length) && decide (UInt64.ofNat xs.length ≤ 71)) = true := by
    rw [Bool.and_eq_true,decide_eq_true_eq,decide_eq_true_eq]
    simp only [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega : xs.length < 2^64)]
    exact count
  have parse := hv.parse7_valid (by omega)
  have ok : ∀ t, Owner.check (((16:Ptr) == 16) && ((0x65a1a8250e4c6bf9:Ptr) == 0x65a1a8250e4c6bf9)) t = .ok () t := fun _ => rfl
  have n : s.readU64 (OwnerPair.message i xs+8) = CashDecoded.amount ix := by
    rw [CashDecoded.amount,← OwnerImage.read64 im 8 (by rw [req.1];decide),UInt64.ofNat_toNat];rfl
  have head : s.readU64 (OwnerPair.message i xs) = 0x65a1a8250e4c6bf9 := by
    apply (AccountImage.tagEq im (by rw [req.1];decide) _).mpr
    rw [req.2]; rfl
  unfold OwnerPair.message at head n
  have go : SolanaM.require (7 ≤ UInt64.ofNat xs.length && UInt64.ofNat xs.length ≤ 71)
      6011 s = .ok () s := by rw [bound]; rfl
  have tag : loadU64 (afterAccsPtr i xs + 8) 0 s = .ok 0x65a1a8250e4c6bf9 s := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero,head]
  have word : loadU64 (afterAccsPtr i xs + 8) 8 s = .ok (CashDecoded.amount ix) s := by
    simp only [loadU64,rawLoadU64,n]
  rw [Release.entry,CollectSequence.bind num,CollectSequence.bind go,CollectSequence.bind parse]
  dsimp only
  rewrite [CollectSequence.bind tag,CollectSequence.bind (ok s),CollectSequence.bind word]
  simp only [execute,paid,setup,Release.accounts,Release.run,beq_self_eq_true,ite_true,GovernRole.assoc]
  rfl

end Program.ReleaseRoute
