import AdlPermitGeneration

namespace Program.AdlPermitIndexed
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
open AdlPermitGuard (Data Built Approved build)
open AdlPermitGeneration (verify stamp)
open AdlPermitPageData (Page Witness)

def prepare (p l r m : Ptr) : SolanaM Unit := do
  build p l
  verify r m
  stamp r m

theorem parts (s : SvmState) (pid a p l r : Ptr) :
    AdlPermitWitness.indexed pid a p l r s = (do
      prepare p l r (s.stackSp-88)
      AdlPermitWitness.page pid r (s.stackSp-88) a : SolanaM Unit) s := by
  simp only [AdlPermitWitness.indexed,prepare,build,verify,stamp,GovernRole.assoc]
  have alloc : stackAlloc 88 s = .ok (s.stackSp-88) {s with stackSp:=s.stackSp-88} := rfl
  rw [bind alloc,bind alloc]

theorem prepared (h : Data s p l r ip layout rec) (room : 184 ≤ s.stackSp.toNat)
    (ok : Approved ip) (active : (leg ip).q ≠ 0) (no : Wire.read ip.data 145 4 = 0) :
    let m := s.stackSp-88
    Spec s (prepare p l r m s) 184 (indexed rec layout (loc ip layout)) ∧
    (∀ t, prepare p l r m s = .ok () t → Witness t r m rec (loc ip layout) (member ip)) := by
  let m := s.stackSp-88
  obtain ⟨step,built⟩ := AdlPermitGuard.buildStep h room ok active no
  have accepted (t : SvmState) (op : prepare p l r m s = .ok () t) :
      Frame s t 184 ∧ indexed rec layout (loc ip layout) ∧
      Witness t r m rec (loc ip layout) (member ip) := by
    obtain ⟨⟨⟩,u,first,rest⟩ := (bind_ok_iff ..).mp op
    have out := built u first
    obtain ⟨width,cap,pageNumber⟩ := step.iff.mp ⟨u,first⟩
    obtain ⟨⟨⟩,v,second,last⟩ := (bind_ok_iff ..).mp rest
    obtain ⟨yes,rfl⟩ := (AdlPermitGeneration.checked (h.later out.frame).recordData h.recSize out.location).mp second
    rw [AdlPermitGeneration.applied] at last
    cases last
    obtain ⟨frame,proof⟩ := AdlPermitGeneration.recorded h out room
    exact ⟨frame,⟨width,cap,pageNumber.1,pageNumber.2,yes⟩,proof⟩
  refine ⟨⟨⟨fun ⟨_,op⟩ => (accepted _ op).2.1,?_⟩,fun _ op => (accepted _ op).1⟩,
    fun _ op => (accepted _ op).2.2⟩
  rintro ⟨width,cap,lo,hi,yes⟩
  obtain ⟨u,first⟩ := step.iff.mpr ⟨width,cap,lo,hi⟩
  have out := built u first
  have second := (AdlPermitGeneration.checked (t:=u) (h.later out.frame).recordData h.recSize out.location).mpr
    ⟨yes,rfl⟩
  unfold GovernProof.Success
  rw [prepare,bind first,bind second]
  exact ⟨_,AdlPermitGeneration.applied ..⟩

abbrev Service (s : SvmState) (pid p l r : Ptr) (rt : Runtime) (ip layout rec : Raw) :=
  ∀ t, prepare p l r (s.stackSp-88) s = .ok () t →
    AdlPermitPage.Service t pid r (s.stackSp-88) rt rec (loc ip layout)

theorem checked (h : Data s p l r ip layout rec) (room : 440 ≤ s.stackSp.toNat)
    (ok : Approved ip) (active : (leg ip).q ≠ 0) (no : Wire.read ip.data 145 4 = 0)
    (acc : Page s pid a rt raw) (svc : Service s pid p l r rt ip layout rec) :
    let y := loc ip layout
    Spec s (AdlPermitWitness.indexed pid a p l r s) 440 (indexed rec layout y ∧
      page rt rec raw y ∧ removable (TickCell.entry raw y.offset) (member ip) (word rec 100).toNat) := by
  rw [parts]
  obtain ⟨prep,witness⟩ := prepared h (by omega) ok active no
  refine GovernCheck.combine (b:=256) prep ?_
  intro t op fr
  have := fr.level
  exact AdlPermitPage.checked (acc.later fr) (witness t op) (by omega) (svc t op)

end Program.AdlPermitIndexed
