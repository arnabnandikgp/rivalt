import ReceiptMaterialEventRemoval

namespace Program.ReceiptMaterialEventDepth
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open ReceiptMaterialRule
open ReceiptMaterialWire
open AccountView (keyPtr dataPtr)
open ReceiptFinalWords
open CollectSequence (bind)
variable {s t : SvmState} {q : Slots} {p : Ptr} {qty wt cash x : Pair}

open ReceiptMaterialEventRemoval (start finish parts)
open CollectLogLevel (Stable)

def prelude (q : Slots) (p : Ptr) : SolanaM Ptr := do
  let e := p+16
  memcpy (e+9) (dataPtr q.r+10) 36
  memcpy (e+45) (dataPtr q.r+78) 2
  memcpy (e+47) (keyPtr q.ip) 32
  memcpy (e+79) (dataPtr q.ex+108) 8
  storeU8 e 87 1
  memcpy (e+88) (dataPtr q.r+80) 10
  storeU64 e 98 1
  memcpy (e+106) (dataPtr q.r+98) 8
  return p

theorem copied (q : Slots) (p : Ptr) : Stable (prelude q p) := by
  unfold prelude
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  intro s x t h
  cases h
  rfl

theorem written (qty wt cash : Pair) (p : Ptr) : Stable (finish qty wt cash p) := by
  unfold finish
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  intro s x t h
  cases h
  rfl

theorem depth (ok : ReceiptMaterial.removed q.ip q.ex q.r qty wt cash s = .ok () t) :
    t.stackSp = s.stackSp-184 := by
  have split : start q =
      (FundBuffer.header 184 163 0x69ba7d4503072022 >>= prelude q) := rfl
  rw [parts,bind_ok_iff] at ok
  obtain ⟨buf,v,op,endOp⟩ := ok
  rw [split,bind_ok_iff] at op
  obtain ⟨p,y,alloc,copy⟩ := op
  obtain ⟨_,z,done,logged⟩ := (bind_ok_iff ..).mp endOp
  have h : t.stackSp = z.stackSp := by cases logged;rfl
  exact h.trans ((written _ _ _ _ _ _ _ done).trans
    ((copied _ _ _ _ _ copy).trans (SweepFeesBuffer.headerDepth alloc)))

end Program.ReceiptMaterialEventDepth
