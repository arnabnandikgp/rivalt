import AdlPermitPage
import AdlPermitMember

namespace Program.AdlPermitGuard
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)

open TickLocationImage (locationBytes)
open GovernInput (Frame below keyAfter)
open CollectSequence (bind)
open GovernCheck (Spec)
open AdlPermitExposure
open Venue.Release (leg)
variable {s t u v : SvmState} {pid r m a p l : Ptr} {rec raw ip layout : Raw}
    {rt : Runtime} {n : Nat}
open AdlPermitPrefix (cut readCut)
open TickMemberFunds (allowed test)
open CancelPriorGate (inspect funds)

theorem sequence {f g : SolanaM Unit} {i j : Nat} {P Q : Prop}
    (first : Spec s (f s) i P)
    (next : ∀ t, f s = .ok () t → Frame s t i → P → Spec t (g t) j Q) :
    Spec s ((f >>= fun _ => g) s) (i+j) (P ∧ Q) :=
  GovernCheck.combine first (fun t op fr => next t op fr (first.iff.mp ⟨t,op⟩))

structure Data (s : SvmState) (p l r : Ptr) (ip layout rec : Raw) : Prop where
  src : BytesAt s p ip.data
  srcLen : 157 ≤ ip.data.length
  srcAbove : s.stackSp.toNat ≤ p.toNat
  index : BytesAt s l layout.data
  idxLen : 64 ≤ layout.data.length
  idxAbove : s.stackSp.toNat ≤ l.toNat
  recordData : BytesAt s r rec.data
  recSize : 124 ≤ rec.data.length
  recordAbove : s.stackSp.toNat ≤ r.toNat

theorem Data.later (h : Data s p l r ip layout rec) (f : Frame s t n) :
    Data t p l r ip layout rec := by
  have := f.level
  exact ⟨OwnerScratch.keepInput h.src h.srcAbove (below f),h.srcLen,
    by have := h.srcAbove;omega,OwnerScratch.keepInput h.index h.idxAbove (below f),h.idxLen,
    by have := h.idxAbove;omega,OwnerScratch.keepInput h.recordData h.recordAbove (below f),
    h.recSize,by have := h.recordAbove;omega⟩

abbrev Approved (ip : Raw) :=
  Portfolio.validLeg (leg ip) = true ∧ test (word ip 45) (word ip 149) = true

theorem legCheck (im : BytesAt s p ip.data) (len : 157 ≤ ip.data.length)
    (above : s.stackSp.toNat ≤ p.toNat) (room : 48 ≤ s.stackSp.toNat) :
    Spec s (AdlPermitWitness.checkLeg p s) (LaneCashLeg.spent s p) (Approved ip) := by
  have parts : AdlPermitWitness.checkLeg p = (do inspect p; funds p : SolanaM Unit) := by
    simp only [AdlPermitWitness.checkLeg,inspect,funds,TickMemberFunds.test,GovernRole.assoc]
  have step := CancelPriorGate.position (AdlPermitPrefix.bytes im 157) (AdlPermitPrefix.length len) room above
  rw [AdlPermitPrefix.position] at step
  rw [parts]
  refine GovernCheck.combine (b:=0) step ?_
  intro t _ fr
  apply GovernCheck.asSpec
  intro u
  have eq := CancelPriorGate.amount (t:=u)
    (AdlPermitPrefix.bytes (OwnerScratch.keepInput im above (below fr)) 157) (AdlPermitPrefix.length len)
  rw [← TickMemberFunds.exact] at eq
  simpa (disch:=decide) only [word,readCut] using eq

def build (p l : Ptr) : SolanaM Unit := do
  let d ← stackAlloc 88
  Tick.memberImage d p (p+81) (← loadU64 p 45) (← loadU64 l 46)

abbrev valid (ip layout : Raw) :=
  0 < word layout 46 ∧ (word layout 46).toNat ≤ 10^15 ∧ TickLocate.valid (loc ip layout)

structure Built (s t : SvmState) (ip layout : Raw) : Prop where
  frame : Frame s t 184
  fields : TickMemberActive.Fields t (s.stackSp-88) (member ip)
  location : BytesAt t (s.stackSp-88) (locationBytes (loc ip layout))
  limits : TickDelta.Limits (member ip)

theorem buildStep (h : Data s p l r ip layout rec) (room : 184 ≤ s.stackSp.toNat)
    (ok : Approved ip) (active : (leg ip).q ≠ 0) (no : Wire.read ip.data 145 4 = 0) :
    Spec s (build p l s) 184 (valid ip layout) ∧
    (∀ t, build p l s = .ok () t → Built s t ip layout) := by
  let d := s.stackSp-88
  let a := {s with stackSp:=d}
  have delta : d.toNat+88 = s.stackSp.toNat := TickBacking.stack s 88 (by omega)
  have low := h.srcAbove
  have srcLen := h.srcLen
  have idxLen := h.idxLen
  have fr : Frame s a 88 := ⟨delta,fun _ _ => rfl,rfl⟩
  have src : AdlPermitMember.Source a d p (cut ip 157) :=
    ⟨AdlPermitPrefix.bytes (OwnerScratch.keepInput h.src low (below fr)) 157,AdlPermitPrefix.length srcLen,
     by rw [AdlPermitPrefix.position];exact ok.1,by change 96 ≤ d.toNat;omega,Nat.le_refl _,by omega⟩
  have money : a.readU64 (p+45) = word ip 45 := OwnerRead.wordAt h.src 45 (by omega)
  have width : a.readU64 (l+46) = word layout 46 := OwnerRead.wordAt h.index 46 (by omega)
  have fraction : a.readU64 (p+149) = word ip 149 := OwnerRead.wordAt h.src 149 (by omega)
  have cash := (TickMemberFunds.exact ..).mp ok.2
  have noOrders : TickMemberRead.orders (cut ip 157) = false := by
    simp (disch:=decide) [TickMemberRead.orders,readCut,no]
  have position := AdlPermitPrefix.position ip
  have step := AdlPermitMember.decision (cash:=word ip 45) (scale:=word layout 46) src
  rw [fraction] at step
  have op : build p l s = Tick.memberImage d p (p+81) (word ip 45) (word layout 46) a := by
    rw [build,bind (show stackAlloc 88 s = .ok d a by rfl),bind (RouteRule.wordLoad ..),
      bind (RouteRule.wordLoad ..),money,width]
  have built (t : SvmState) (run : build p l s = .ok () t) : Built s t ip layout := by
    rw [op] at run
    have out := (step.2 t run).2
    simp only [position,noOrders,active,Bool.false_eq_true,ite_false] at out
    have level : t.stackSp.toNat+96 = d.toNat := out.1.level
    have bounds := LaneCashFields.priorBound ok.1
    exact ⟨⟨by omega,fun j _ => out.1.keep j (by change d.toNat ≤ _;omega) (by omega),out.1.quiet⟩,
      out.2.1,out.2.2,(TickDelta.bounds active bounds.2 bounds.1 cash).1⟩
  refine ⟨⟨?_,fun t run => (built t run).frame⟩,built⟩
  rw [op,GovernProof.Success,step.1]
  have nz : 0 < word layout 46 ↔ 0 < (word layout 46).toNat := UInt64.lt_iff_toNat_lt
  simp only [AdlPermitMember.Eligible,AdlPermitMember.Sized,TickMemberImage.LocationOK,valid,
    position,noOrders,active,cash,nz,true_and,true_implies,false_or,Bool.false_eq_true,
    ne_eq,not_false_eq_true,and_assoc]
  rfl

end Program.AdlPermitGuard
