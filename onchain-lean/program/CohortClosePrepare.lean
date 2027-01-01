import CohortCloseParents
import CohortCloseReceiverKeys
import CohortClosePreserve

namespace Program.CohortClosePrepare
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CohortCloseRule
open CohortCloseWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows tail post out : List Row} {b : Bundle} {q : Slots}
open CohortCloseView (View)
open CohortCloseMarkers (Images)
open CohortCloseCreateRule (Permit Written issue)
open CohortCloseReceiverKeys (Keyed)
open CohortCloseSpace (Space)
open GovernInput (Frame)
open Governance (field)
variable {rb gb : UInt8}

def start (q : Slots) : SolanaM Unit := do
  CohortCloseHeader.read q
  CohortCloseParents.run q
  issue q.posts

def endStep (q : Slots) : SolanaM Unit := do
  CohortCloseReceiverKeys.run q
  SolanaM.require (q.len >= 84) Err.invalidInstructionData

theorem parts (q : Slots) :
    CohortCloseWire.init q = (do start q;endStep q : SolanaM Unit) := by
  simp only [CohortCloseWire.init,CohortCloseAccounts.prepare,start,CohortCloseHeader.read,
    CohortCloseMarkers.identify,CohortCloseParents.run,FlatDefaultPrepare.cash,issue,endStep,
    CohortCloseReceiverKeys.run,GovernRole.assoc]
  rfl

structure Bank (s : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes) (b : Bundle) : Prop where
  image : Images s q rt b
  view : View s q msg b
  layout : Space q b
  len : msg.length = q.len.toNat
  room : 928 ≤ s.stackSp.toNat
  domain : header rt b → CohortCloseParents.Service s q rt b
  system : header rt b → ∀ u, CohortCloseParents.run q s = .ok () u →
    CohortCloseCreateRule.Bank u q.posts rt msg b.posts
  keys : header rt b → ∀ u v, CohortCloseParents.run q s = .ok () u →
    issue q.posts u = .ok () v →
    CohortCloseReceiverKeys.Service v q rt b ∧ 720 ≤ v.stackSp.toNat

structure Opened (s t : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes) (b : Bundle)
    (rb gb : UInt8) : Prop where
  header : header rt b
  parents : parents rt b
  creation : Permit rt msg b.posts rb gb
  paid : ∃ u, CohortCloseParents.run q s = .ok () u ∧ Frame s u 928 ∧
    issue q.posts u = .ok () t ∧ Written u t q.posts rt b.posts rb gb
  retained : View t q msg b

structure Prepared (s t : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes) (b : Bundle)
    (rb gb : UInt8) : Prop where
  ready : ∃ v, Opened s v q rt msg b rb gb ∧ Frame v t 720
  receiver : Keyed rt b
  length : 84 ≤ msg.length
  retained : View t q msg b

variable (h : Bank s q rt msg b)
include h

theorem paid (op : start q s = .ok () t) : ∃ rb gb, Opened s t q rt msg b rb gb := by
  simp only [start,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨_,read,u,parents,rent⟩ := op
  obtain ⟨hd,rfl⟩ := (CohortCloseHeader.checked h.image).mp read
  have spec := CohortCloseParents.checked h.view hd (h.domain hd) h.room
  have fr := spec.frame _ parents
  obtain ⟨rb,gb,permit,paid⟩ := CohortCloseCreatePair.accepted
    (h.system hd u parents) h.layout.posts hd.1 rent
  exact ⟨rb,gb,hd,spec.iff.mp ⟨u,parents⟩,permit,⟨u,parents,fr,rent,paid⟩,
    CohortClosePreserve.retained h.layout paid (h.view.later fr)⟩

theorem issued (hd : header rt b) (linked : parents rt b) (permit : Permit rt msg b.posts rb gb) :
    ∃ t, start q s = .ok () t ∧ Opened s t q rt msg b rb gb := by
  have spec := CohortCloseParents.checked h.view hd (h.domain hd) h.room
  obtain ⟨u,ok⟩ := spec.iff.mpr linked
  have fr := spec.frame _ ok
  obtain ⟨t,step,paid⟩ := CohortCloseCreatePair.possible
    (h.system hd u ok) h.layout.posts hd.1 permit
  refine ⟨t,?_,hd,linked,permit,⟨u,ok,fr,step,paid⟩,
    CohortClosePreserve.retained h.layout paid (h.view.later fr)⟩
  simp only [start,bind_ok_iff,OwnerContext.one]
  exact ⟨s,(CohortCloseHeader.checked h.image).mpr ⟨hd,rfl⟩,u,ok,step⟩

theorem remaining (r : Opened s v q rt msg b rb gb) :
    GovernCheck.Spec v (endStep q v) 720 (Keyed rt b ∧ 84 ≤ msg.length) := by
  obtain ⟨u,parents,_,rent,_⟩ := r.paid
  obtain ⟨keys,depth⟩ := h.keys r.header u v parents rent
  have test (z a : SvmState) :
      SolanaM.require (q.len >= 84) Err.invalidInstructionData z = .ok () a ↔
      84 ≤ msg.length ∧ a = z := by
    rw [require_ok_iff,decide_eq_true_eq,ge_iff_le,UInt64.le_iff_toNat_le,h.len]
    rfl
  unfold endStep
  exact GovernCheck.combine (b:=0) (CohortCloseReceiverKeys.checked r.retained r.header keys depth)
    fun z _ _ => GovernCheck.asSpec (test z)

theorem accepted (op : CohortCloseWire.init q s = .ok () t) :
    ∃ rb gb, Prepared s t q rt msg b rb gb := by
  rw [parts] at op
  obtain ⟨⟨⟩,v,one,two⟩ := (bind_ok_iff ..).mp op
  obtain ⟨rb,gb,a⟩ := paid h one
  have spec := remaining h a
  obtain ⟨keys,width⟩ := spec.iff.mp ⟨t,two⟩
  have frame := spec.frame _ two
  exact ⟨rb,gb,⟨v,a,frame⟩,keys,width,a.retained.later frame⟩

theorem possible (hd : header rt b) (linked : parents rt b) (permit : Permit rt msg b.posts rb gb)
    (keys : Keyed rt b) (wide : 84 ≤ msg.length) :
    ∃ t, CohortCloseWire.init q s = .ok () t ∧ Prepared s t q rt msg b rb gb := by
  obtain ⟨v,one,a⟩ := issued h hd linked permit
  have spec := remaining h a
  obtain ⟨t,two⟩ := spec.iff.mpr ⟨keys,wide⟩
  have frame := spec.frame _ two
  rw [parts]
  exact ⟨t,(bind_ok_iff ..).mpr ⟨(),v,one,two⟩,⟨v,a,frame⟩,keys,wide,a.retained.later frame⟩

end Program.CohortClosePrepare
