import ReceiptFinalOffer
import ReceiptFinalSpace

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

abbrev read (q : Slots) (b : Bundle) :=
  ReceiptFinalPlan.trusted (dataPtr q.i) (dataPtr q.w) (dataPtr q.pool) (amountWord b)

theorem limitsOk (x n v p : Nat) :
    (((p < 2^127 ∧ n ≤ cap) ∧ x ≤ cap-n) ∧ n ≤ v) ↔
      p < 2^127 ∧ x+n ≤ cap ∧ n ≤ v := by omega

theorem good (v hi n z : Ptr)
    (hh : hi < 0x8000000000000000 ↔ available b < 2^127)
    (nv : n.toNat = refund b) (iv : v.toNat = funded b) (cv : z.toNat = custody b)
    (fit : n.toNat ≤ Cash.cap.toNat) :
    (hi < 0x8000000000000000 && n <= Cash.cap && v <= Cash.cap-n && n <= z) = true ↔ trusted b := by
  rw [Bool.and_eq_true,Bool.and_eq_true,Bool.and_eq_true,decide_eq_true_eq,hh,
      decide_eq_true_eq,decide_eq_true_eq,decide_eq_true_eq,UInt64.le_iff_toNat_le,
      UInt64.le_iff_toNat_le,UInt64.le_iff_toNat_le,minus fit,iv,cv,nv]
  exact limitsOk _ _ _ _

theorem trustedGate (im : Data s q msg b) (w : Width b) (a : eligible b) :
    read q b s = .ok () t ↔ trusted b ∧ t = s := by
  have i : Field s (dataPtr q.i) b.i 92 := ⟨im.i.bytes,w.i⟩
  have c : Field s (dataPtr q.w) b.w 165 := ⟨im.w.bytes,w.w⟩
  have h : Field s (dataPtr q.pool) b.pool 88 := ⟨im.pool.bytes,w.pool⟩
  have iv : (s.readU64 (dataPtr q.i+76)).toNat = funded b := i.eight 76
  have cv : (s.readU64 (dataPtr q.w+64)).toNat = custody b := c.eight 64
  have av : val (piece s (dataPtr q.pool) 48) = available b := h.value 48
  have test : s.readU64 (dataPtr q.pool+56) < 0x8000000000000000 ↔ available b < 2^127 := by
    rw [←av]
    exact FlatDefaultDebt.beforeSign (s.readU64 (dataPtr q.pool+48)) (s.readU64 (dataPtr q.pool+56))
  have fit : (amountWord b).toNat ≤ Cash.cap.toNat := by rw [one a];exact (claimsChecked a).headroom
  rw [read,ReceiptFinalPlan.trusted,load,load,load,require_ok_iff]
  exact and_congr_left' (good _ _ _ _ test (one a) iv cv fit)

def ready (q : Slots) : SolanaM Unit := do
  let allocated ← SweepFees.total (dataPtr q.l)
  SolanaM.require (allocated <= (← loadU64 (dataPtr q.w) 64)) 6013

theorem balances (im : Data s q msg b) (w : Width b) :
    ready q s = .ok () t ↔ enough b ∧ t = s := by
  have h : Field s (dataPtr q.w) b.w 165 := ⟨im.w.bytes,w.w⟩
  have cv : (s.readU64 (dataPtr q.w+64)).toNat = custody b := h.eight 64
  rw [ready,bind_ok_iff,SweepFeesMath.total (b:=b.cash.cash) im.l.bytes w.l]
  by_cases fit : allocated b ≤ cap
  · have pooled : (SweepFeesMath.pooled b.cash.cash).toNat = allocated b := SweepFeesMath.pooledNat fit
    rw [ite_eq_left fit]
    simp only [SvmStep.ok.injEq,and_assoc,exists_eq_left',exists_and_left,load,require_ok_iff,decide_eq_true_eq,
      UInt64.le_iff_toNat_le,cv,pooled,enough,and_iff_right fit]
  · rw [ite_eq_right fit]
    simp [enough,fit]

abbrev transfer (q : Slots) (b : Bundle) :=
  ReceiptFinalPlan.transfer q.d q.mint q.v q.x q.w q.tok (amountWord b)
abbrev limits (q : Slots) (b : Bundle) :=
  ReceiptFinalPlan.room (dataPtr q.i) (dataPtr q.j) (dataPtr q.g) (amountWord b)
abbrev refundTo (q : Slots) (b : Bundle) :=
  ReceiptFinalPlan.returned (dataPtr q.i) (dataPtr q.j) (dataPtr q.g) (amountWord b) (dustWord b)
abbrev canFinish (q : Slots) (b : Bundle) :=
  ReceiptFinalPlan.admit (dataPtr q.l) (dataPtr q.pool) (dataPtr q.g)
    (amountWord b) (release b).lo (release b).hi
abbrev releaseTo (q : Slots) (b : Bundle) :=
  ReceiptFinalPlan.write (dataPtr q.l) (dataPtr q.pool) (dataPtr q.g)
    (amountWord b) (release b).lo (release b).hi
abbrev emit (q : Slots) (b : Bundle) :=
  ReceiptFinalPlan.event q.d q.m q.r q.v q.g (release b).lo (release b).hi (amountWord b) (dustWord b)

def check (q : Slots) (b : Bundle) : SolanaM Unit := do
  ready q
  if 0 < draw b.r then read q b else pure ()

def process (q : Slots) (b : Bundle) : SolanaM Unit := do
  transfer q b
  if 0 < draw b.r then
    limits q b
    refundTo q b

def close (q : Slots) (b : Bundle) : SolanaM Unit := do
  canFinish q b
  releaseTo q b
  emit q b

theorem checked (im : Data s q msg b) (w : Width b) (a : eligible b) :
    check q b s = .ok () t ↔ backing b ∧ t = s := by
  rw [check,bind_ok_iff]
  simp only [OwnerContext.one,balances im w]
  by_cases pos : 0 < draw b.r
  · simp only [pos,ite_true,backing,true_implies]
    constructor
    · rintro ⟨_,⟨ok,rfl⟩,h⟩
      obtain ⟨v,rfl⟩ := (trustedGate im w a).mp h
      exact ⟨⟨ok,v⟩,rfl⟩
    · rintro ⟨⟨ok,v⟩,rfl⟩
      exact ⟨_,⟨ok,rfl⟩,(trustedGate im w a).mpr ⟨v,rfl⟩⟩
  · simp [pos,backing,Pure.pure,SolanaM.pure]
    <;> grind

theorem active (pos : 0 < draw b.r) :
    (word b.r.raw 298 != 0) = true := by
  rw [bne_iff_ne,ne_eq,←UInt64.toNat_inj,UInt64.toNat_zero,wordNat]
  exact Nat.ne_of_gt pos

theorem empty (no : ¬0 < draw b.r) :
    (word b.r.raw 298 != 0) = false := by
  rw [← Bool.not_eq_true,bne_iff_ne,ne_eq,←UInt64.toNat_inj,UInt64.toNat_zero,wordNat]
  unfold draw atoms at no
  omega

theorem idle (q : Slots) (no : refund b = 0) : transfer q b = pure () := by
  have word : amountWord b = 0 := by rw [amountWord,no];rfl
  rw [transfer,ReceiptFinalPlan.transfer,word]
  rfl

end Program.ReceiptFinalCover
