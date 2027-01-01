import SweepFeesClassify

namespace Program.SweepFeesEligible
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open SweepFeesRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open SweepFeesWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open SweepFeesMath (plus minus before able)
open LaneEndSigns (wordNat)
open SweepFeesClassify (Balances widths)

def eligible (q : Slots) (n : Ptr) := SweepFees.eligible (dataPtr q.l) (dataPtr q.f)
  (dataPtr q.i) (dataPtr q.v) (dataPtr q.w) n

theorem load {α : Type} (s : SvmState) (a i : Ptr) (k : Ptr → SolanaM α) :
    (loadU64 a i >>= k) s = k (s.readU64 (a+i)) s := rfl

theorem readByte {α : Type} (s : SvmState) (a i : Ptr) (k : UInt8 → SolanaM α) :
    (loadU8 a i >>= k) s = k (s.mem (a+i)) s := rfl

theorem requireStep {α : Type} {x : α} {g : Bool} {c : Ptr} {k : Unit → SolanaM α} :
    (SolanaM.require g c >>= k) s = .ok x t ↔ g = true ∧ k () s = .ok x t := by
  cases g <;> simp [Bind.bind,SolanaM.bind,SolanaM.require,SolanaM.pure,SolanaM.fail]

theorem totalStep {k : Ptr → SolanaM Ptr} (im : BytesAt s p b.l.raw.data)
    (wide : 76 ≤ b.l.raw.data.length) :
    (SweepFees.total p >>= k) s = .ok n t ↔ allocated b ≤ cap ∧
      k (SweepFeesMath.pooled b) s = .ok n t := by
  simp only [Bind.bind,SolanaM.bind,SweepFeesMath.total im wide]
  by_cases fit : allocated b ≤ cap
  · simp only [fit,ite_true,true_and]
  · simp [fit]

def issued (b : Bundle) (n : Ptr) := word b.f.raw 52 +
  (if n == 0 then 0 else (n+(byte b.f.raw 60).toUInt64)/4)

theorem issuedNat (eq : n.toNat = atoms b) (ok : before b) (small : carry b < 4) :
    (issued b n).toNat = payout b := by
  have cap : atoms b ≤ cap := by unfold before at ok;omega
  have ins := (SweepFeesMath.split eq cap small).insurance
  unfold issued
  by_cases z : n = 0
  · have empty : atoms b = 0 := by rw [←eq,z];rfl
    rw [ite_eq_left (beq_iff_eq.mpr z),UInt64.add_zero,wordNat,payout,share,units,empty]
    unfold accrued
    omega
  · have nz : atoms b ≠ 0 := fun h => z (UInt64.toNat_inj.mp (eq.trans h))
    have fit := (ok.resolve_left nz).2.2.1
    rw [ite_eq_right (mt beq_iff_eq.mp z),plus (by rw [wordNat,ins];exact fit),wordNat,ins]

theorem headroom (a f : Ptr) :
    f ≤ Cash.cap ∧ a ≤ Cash.cap-f ↔ f.toNat+a.toNat ≤ cap := by
  have high : Cash.cap.toNat = cap := rfl
  rw [UInt64.le_iff_toNat_le,high,UInt64.le_iff_toNat_le]
  by_cases small : f.toNat ≤ cap
  · rw [minus (by rw [high];exact small),high]
    omega
  · omega

abbrev terms (b : Bundle) (n : Ptr) :=
  0 < issued b n ∧ allocated b ≤ cap ∧ SweepFeesMath.pooled b ≤ word b.w.raw 64 ∧
  word b.i.raw 76 ≤ word b.v.raw 64 ∧ byte b.f.raw 60 < 4 ∧
  issued b n ≤ word b.l.raw 52+n ∧ word b.i.raw 76 ≤ Cash.cap ∧
  issued b n ≤ Cash.cap-word b.i.raw 76

theorem exactTerms (eq : n.toNat = atoms b) (ok : before b) :
    terms b n ↔ able b := by
  have fit : terms b n → allocated b ≤ cap ∧ carry b < 4 := fun h =>
    ⟨h.2.1,UInt8.lt_iff_toNat_lt.mp h.2.2.2.2.1⟩
  by_cases yes : allocated b ≤ cap ∧ carry b < 4
  · have active : atoms b ≤ active b := by unfold before at ok;omega
    have bound : posted b + atoms b < 2^64 := by unfold allocated cap at yes;omega
    have transfer := issuedNat eq ok yes.2
    have sum : (word b.l.raw 52+n).toNat = posted b + atoms b := by
      rw [plus (by rw [eq,wordNat];exact bound),wordNat,eq]
    unfold terms
    rw [headroom,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,UInt64.le_iff_toNat_le,
      UInt8.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,transfer,sum,SweepFeesMath.pooledNat yes.1,
      wordNat,wordNat,wordNat]
    rfl
  · exact iff_of_false (mt fit yes) (fun a => yes ⟨a.2.1,a.2.2.2.2.1⟩)

set_option maxRecDepth 3000 in
theorem step {x : Ptr} (head : header rt b) (im : Balances s q b)
    (eq : n.toNat = atoms b) (ok : before b) :
    eligible q n s = .ok x t ↔ able b ∧ x = amount b ∧ t = s := by
  obtain ⟨lw,fw,iw,vw,ww⟩ := widths head
  have c : s.mem (dataPtr q.f+60) = byte b.f.raw 60 := AccountImage.asByte im.fees 60 (by omega)
  have i : s.readU64 (dataPtr q.f+52) = word b.f.raw 52 := OwnerRead.wordAt im.fees 52 (by omega)
  have j : s.readU64 (dataPtr q.i+76) = word b.i.raw 76 := OwnerRead.wordAt im.ins 76 (by omega)
  have l : s.readU64 (dataPtr q.l+52) = word b.l.raw 52 := OwnerRead.wordAt im.ledger 52 (by omega)
  have v : s.readU64 (dataPtr q.v+64) = word b.v.raw 64 := OwnerRead.wordAt im.vault 64 (by omega)
  have w : s.readU64 (dataPtr q.w+64) = word b.w.raw 64 := OwnerRead.wordAt im.source 64 (by omega)
  have same (h : able b) : issued b n = amount b := UInt64.toNat_inj.mp
    ((issuedNat eq ok h.2.2.2.2.1).trans (SweepFeesMath.amountNat (SweepFeesMath.stages.mpr ⟨ok,h⟩)).symm)
  unfold eligible SweepFees.eligible
  rw [readByte,c,load,i,requireStep,totalStep im.ledger lw,load,j,load,w,load,v,requireStep,
      load,l,requireStep,pure_ok_iff]
  simp only [Bool.and_eq_true,decide_eq_true_eq,ge_iff_le,gt_iff_lt]
  constructor
  · rintro ⟨a,d,⟨⟨e,f⟩,g⟩,⟨⟨h,k⟩,last⟩,hit,hs⟩
    have enough := (exactTerms eq ok).mp ⟨a,d,e,f,g,h,k,last⟩
    exact ⟨enough,hit.trans (same enough),hs⟩
  · rintro ⟨enough,hx,hs⟩
    obtain ⟨a,d,e,f,g,h,k,last⟩ := (exactTerms eq ok).mpr enough
    exact ⟨a,d,⟨⟨e,f⟩,g⟩,⟨⟨h,k⟩,last⟩,hx.trans (same enough).symm,hs⟩

end Program.SweepFeesEligible
