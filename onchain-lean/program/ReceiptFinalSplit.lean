import ReceiptFinalCover

namespace Program.ReceiptFinalCover
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptFinalWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open ReceiptFinalHistorical
open ReceiptFinalData (Data Width)
open ReceiptFinalWords (Pair)
open ReceiptFinalMath (val)
open ReceiptFinalFields (Field piece)
open ReceiptFinalReserve (funds claimsChecked)
open SweepFeesEligible (load requireStep)
open LaneEndSigns (wordNat)

open ReceiptFinalOffer (amountWord dustWord release one dust encoded finish)
open ReceiptFinalSpace (Space)
open SweepFeesMath (plus minus)


theorem chunks (q : Slots) (b : Bundle) :
    finish q b = (do
      ready q
      if word b.r.raw 298 != 0 then
        read q b
        transfer q b
        limits q b
        refundTo q b
      close q b : SolanaM Unit) := by
  simp only [finish,ReceiptFinal.finish,ready,close,ReceiptFinal.post,GovernRole.assoc,
    read,transfer,limits,refundTo,canFinish,releaseTo,emit]

theorem glue (r a c x y z : SolanaM Unit) (f : Bool) (P : Prop) [Decidable P]
    (agree : f = true ↔ P) (idle : ¬ P → c = pure ()) :
    (do
      r
      if f then
        a
        c
        x
        y
      z : SolanaM Unit) = (do
      (do r; if P then a else pure ())
      (do c; if P then do x; y)
      z : SolanaM Unit) := by
  by_cases p : P
  · simp only [agree.mpr p,p,ite_true,GovernRole.assoc]
  · have no : ¬ (f = true) := fun h => p (agree.mp h)
    simp only [no,p,Bool.false_eq_true,ite_false,idle p,GovernRole.assoc,CreateInvoke.pureBind]

theorem split (ok : eligible b) :
    finish q b = (do
      check q b
      process q b
      close q b : SolanaM Unit) := by
  rw [chunks]
  exact glue _ _ _ _ _ _ _ (0 < draw b.r) (by
    rw [bne_iff_ne,ne_eq,←UInt64.toNat_inj,UInt64.toNat_zero,wordNat]
    exact Nat.ne_zero_iff_zero_lt) (fun no => idle q ((claimsChecked ok).zero (by omega)).2.1)

end Program.ReceiptFinalCover
