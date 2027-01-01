import ReceiptFinalReconcile
import ReceiptFinalResume

namespace Program.ReceiptFinalOffer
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

open ReceiptFinalReconcile (owed owedVal)

def amountWord (b : Bundle) := UInt64.ofNat (refund b)
def dustWord (b : Bundle) := UInt64.ofNat (carry b)
def release (b : Bundle) : Pair :=
  ⟨UInt64.ofNat (released b),UInt64.ofNat (released b / 2^64)⟩
def reserved (s : SvmState) (q : Slots) :=
  ReceiptFinalPlan.release (piece s (dataPtr q.r) 306) (piece s (dataPtr q.g) 62)
    (piece s (dataPtr q.r) 322) (owed s q)
def finish (q : Slots) (b : Bundle) := ReceiptFinal.finish q.d q.m q.i q.mint q.v q.l q.x q.w
  q.pool q.j q.tok q.r q.g (word b.r.raw 298) (release b).lo (release b).hi
    (amountWord b) (dustWord b)

theorem one (ok : eligible b) : (amountWord b).toNat = refund b := by
  rw [amountWord,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (Nat.lt_of_le_of_lt (claimsChecked ok).headroom (by decide : cap < 2^64))]

theorem dust (ok : eligible b) : (dustWord b).toNat = carry b := by
  rw [dustWord,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (Nat.lt_trans (claimsChecked ok).subatom (by decide : scale < 2^64))]

theorem encoded (ok : eligible b) : val (release b) = released b := by
  have cap := (claimsChecked ok).bounded
  unfold ReceiptFinalHistorical.cap scale at cap
  simp only [release,val,WideValue.join,UInt64.toNat_ofNat']
  omega

theorem amountOf (x : Pair) (old : Ptr) (ok : eligible b) (dueEq : val x = due b.r b.g)
    (priorEq : old.toNat = prior b) :
    ReceiptFinalPlan.refund x old = amountWord b ∧
    ReceiptFinalPlan.carry x old = dustWord b := by
  have le := Nat.le_trans (funds ok).due (Nat.le_trans (Nat.le_add_left _ _) (funds ok).cap)
  have lo := (funds ok).prior
  obtain ⟨u,v⟩ := ReceiptFinalMath.division (x:=x) (by rw [dueEq];exact le)
  simp only [←UInt64.toNat_inj,one ok,dust ok,ReceiptFinalPlan.refund,ReceiptFinalPlan.carry,
    UInt64.toNat_add,UInt64.toNat_div,UInt64.toNat_mod,
    show FlatDefaultPlan.scale.toNat = scale by rfl,u,v,dueEq,priorEq,refund,carry]
  unfold scale cap at *
  omega

theorem samePair {x y : Pair} (lo : x.lo = y.lo) (hi : x.hi = y.hi) : x = y := by
  cases x
  cases y
  simp only [Pair.mk.injEq]
  exact ⟨lo,hi⟩

theorem reservedEq (im : Data s q msg b) (w : Width b) (ok : eligible b) :
    reserved s q = release b := by
  have h : Field s (dataPtr q.r) b.r 370 := ⟨im.r.bytes,w.r⟩
  have k : Field s (dataPtr q.g) b.g 103 := ⟨im.g.bytes,w.g⟩
  have c : val (piece s (dataPtr q.r) 306) = claims b.r := h.value 306
  have e : val (piece s (dataPtr q.r) 322) = earmarked b.r := h.value 322
  have d : val (piece s (dataPtr q.g) 62) = paid b.g := k.value 62
  have p := owedVal im w ok.1
  have same : val (reserved s q) = val (release b) := by
    have left := ReceiptFinalMath.subNat (x:=piece s (dataPtr q.r) 306)
      (y:=piece s (dataPtr q.g) 62) (by rw [c,d];exact (funds ok).valid)
    have right := ReceiptFinalMath.subNat (x:=piece s (dataPtr q.r) 322)
      (y:=owed s q) (by rw [e,p];exact (funds ok).due)
    rw [reserved,ReceiptFinalPlan.release,ReceiptFinalMath.addNat (by
      rw [left,right,c,d,e,p];exact Nat.lt_of_le_of_lt (claimsChecked ok).bounded (by decide)),
      left,right,c,d,e,p,encoded ok]
  rw [← ReceiptFinalMath.same,Pair.same,Bool.and_eq_true,beq_iff_eq,beq_iff_eq] at same
  exact samePair same.1 same.2

theorem selected (im : Data s q msg b) (w : Width b) (ok : eligible b) :
    ReceiptFinalWire.run q s = finish q b s := by
  have h : Field s (dataPtr q.r) b.r 370 := ⟨im.r.bytes,w.r⟩
  have k : Field s (dataPtr q.g) b.g 103 := ⟨im.g.bytes,w.g⟩
  have j : Field s (dataPtr q.j) b.j 204 := ⟨im.j.bytes,w.j⟩
  have v : val (piece s (dataPtr q.j) 132) = prior b := j.value 132
  have old := (ReceiptFinalFields.loVal (x:=piece s (dataPtr q.j) 132)
    (by rw [v];exact Nat.lt_trans ok.2.1 (by decide))).2.trans v
  obtain ⟨a,d⟩ := amountOf _ _ ok (owedVal im w ok.1) old
  have r := reservedEq im w ok
  rw [ReceiptFinalWire.run,ReceiptFinal.settle,
    CollectSequence.bind ((ReceiptFinalResume.checked h k).mpr ⟨ok.1,rfl⟩),
    CollectSequence.bind ((ReceiptFinalReconcile.checked im w ok.1).mpr ⟨ok,rfl⟩),
    load,ReceiptFinalFields.read,ReceiptFinalFields.read,ReceiptFinalFields.read,
    ReceiptFinalFields.read,load]
  unfold finish
  rw [←a,←d,←r,←OwnerRead.wordAt im.r.bytes 298 (by have := w.r;omega)]
  rfl

theorem checked (im : Data s q msg b) (w : Width b) :
    ReceiptFinalWire.run q s = .ok () t ↔ eligible b ∧ finish q b s = .ok () t := by
  constructor
  · intro op
    have init := op
    simp only [ReceiptFinalWire.run,ReceiptFinal.settle,bind_ok_iff,OwnerContext.one] at init
    obtain ⟨_,start,_,nextOp,_⟩ := init
    obtain ⟨a,rfl⟩ := (ReceiptFinalResume.checked
      (r:=b.r) (g:=b.g) ⟨im.r.bytes,w.r⟩ ⟨im.g.bytes,w.g⟩).mp start
    have yes := ((ReceiptFinalReconcile.checked im w a).mp nextOp).1
    rw [selected im w yes] at op
    exact ⟨yes,op⟩
  · rintro ⟨yes,op⟩
    rw [selected im w yes]
    exact op

end Program.ReceiptFinalOffer
