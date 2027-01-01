import ReceiptFinalCover
import ReceiptFinalRows
import FlatDefaultBalances

namespace Program.ReceiptFinalMove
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

open ReceiptFinalToken (Refund Service returnPayment Returned)
open ReceiptFinalRows (Rows)
open ReceiptFinalCover (transfer)
open FlatDefaultToken (Called)
open FundSpec (Spec)

abbrev Call (s t : SvmState) (b : Bundle) :=
  Called s t 440 (payment b) (fun u => CashVaultSigner.Signer u (CashSigner.group s) b.d.raw)

structure Paid (s t : SvmState) (q : Slots) (b : Bundle) : Prop where
  rows : Rows s t t q b [5,8]
  called : (0 < refund b ∧ Call s t b) ∨ (refund b = 0 ∧ t = s)

theorem positive (a : eligible b) (pos : 0 < refund b) : 0 < draw b.r :=
  Nat.lt_of_lt_of_le pos (claimsChecked a).limit

theorem sourceImage (im : Data s q msg b) (w : Width b) :
    s.readU64 (dataPtr q.v+64) = word b.v.raw 64 ∧
      s.readU64 (dataPtr q.w+64) = word b.w.raw 64 :=
  ⟨OwnerRead.wordAt im.v.bytes 64 (Nat.le_trans (by decide) w.v),
   OwnerRead.wordAt im.w.bytes 64 (Nat.le_trans (by decide) w.w)⟩

def verify (q : Slots) (b : Bundle) : SolanaM Unit := do
  SolanaM.require (amountWord b <= 0xffffffffffffffff-word b.v.raw 64) 6013
  FlatDefault.balances q.v q.w (word b.v.raw 64 + amountWord b) (word b.w.raw 64 - amountWord b)

theorem sent (im : Data s q msg b) (w : Width b) (a : eligible b) (pos : 0 < refund b) :
    transfer q b s = (do returnPayment q b;verify q b : SolanaM Unit) s := by
  have yes : (amountWord b != 0) = true := by
    rw [bne_iff_ne,ne_eq,←UInt64.toNat_inj,one a,UInt64.toNat_zero]
    exact Nat.ne_of_gt pos
  rw [transfer,ReceiptFinalPlan.transfer,ite_eq_left yes,load,load,
    (sourceImage im w).1,(sourceImage im w).2]
  rfl

theorem loaded (w : Width b) (a : eligible b) (back : trusted b) (ok : token b)
    (out : Returned s t q b) : verify q b t = .ok () t := by
  have cap : (word b.v.raw 64).toNat ≤ (0xffffffffffffffff:Ptr).toNat := by
    have h := (word b.v.raw 64).toNat_lt
    change _ ≤ 18446744073709551615
    omega
  have credit : (word b.v.raw 64 + amountWord b).toNat = source b + refund b := by
    rw [plus (by rw [one a,wordNat];exact ok.2),one a,wordNat]
  have debit : (word b.w.raw 64 - amountWord b).toNat = custody b - refund b := by
    rw [minus (by rw [one a,wordNat];exact back.2.2),one a,wordNat]
  have can : (amountWord b ≤ 0xffffffffffffffff-word b.v.raw 64) := by
    rw [UInt64.le_iff_toNat_le,minus cap,one a,wordNat,
      show (0xffffffffffffffff:Ptr).toNat = 18446744073709551615 by rfl]
    have fit := ok.2
    unfold source atoms at fit
    omega
  have x := FlatDefaultBalances.amount (Nat.le_trans (by decide : 72 ≤ 165) w.v) out.1.source credit
  have y := FlatDefaultBalances.amount (Nat.le_trans (by decide : 72 ≤ 165) w.w) out.1.custody debit
  rw [verify,CollectSequence.bind (show SolanaM.require (amountWord b <=
      0xffffffffffffffff-word b.v.raw 64) 6013 t = .ok () t by
      rw [require_ok_iff,decide_eq_true_eq];exact ⟨can,rfl⟩),FlatDefault.balances,load,load,x,y]
  simp [SolanaM.require,SolanaM.pure]

theorem checked (im : Data s q msg b) (w : Width b) (sp : Space q b)
    (room : 440 < s.stackSp.toNat) (hi : s.stackSp.toNat ≤ STACK_MEM_HI.toNat)
    (a : eligible b) (back : backing b) (service : 0 < refund b → Service s q b) :
    Spec s (transfer q b) (0 < refund b → token b) (fun t => Paid s t q b) := by
  by_cases pos : 0 < refund b
  · have draw := positive a pos
    have tok := ReceiptFinalToken.sent im w sp room hi (service pos)
    constructor
    · intro ok
      obtain ⟨t,x⟩ := tok.complete (ok pos)
      exact ⟨t,by rw [sent im w a pos,CollectSequence.bind x]
                  exact loaded w a (back.2 draw) (ok pos) (tok.committed x).2⟩
    · intro u run
      rw [sent im w a pos,bind_ok_iff,OwnerContext.one] at run
      obtain ⟨t,x,y⟩ := run
      obtain ⟨ok,e⟩ := tok.committed x
      rw [loaded w a (back.2 draw) ok e] at y
      cases y
      have level := e.2.level
      exact ⟨fun _ => ok,ReceiptFinalRows.paid e.1 (by omega) w draw pos,
        .inl ⟨pos,e.2⟩⟩
  · have none : (amountWord b != 0) = false := by
      rw [←Bool.not_eq_true,bne_iff_ne,ne_eq,←UInt64.toNat_inj,one a,UInt64.toNat_zero]
      omega
    have done : transfer q b s = .ok () s := by rw [transfer,ReceiptFinalPlan.transfer,none];rfl
    refine ⟨fun _ => ⟨s,done⟩,?_⟩
    intro u h
    rw [done] at h
    cases h
    exact ⟨fun e => False.elim (pos e),ReceiptFinalRows.unchanged im pos,.inr ⟨by omega,rfl⟩⟩

end Program.ReceiptFinalMove
