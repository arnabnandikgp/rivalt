import OwnerTriple

namespace Program.OwnerCloseSpec
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerEntry OwnerThree OwnerErrors OwnerEvents
open OwnerTriple

abbrev disc : UInt64 := 0xaa4ea730f1878f3b

theorem request : Request OwnerClose.tag 8 disc := by
  constructor <;> decide

theorem route (s : SvmState) (i len : Ptr) (xs : List SerializedAccSpec) :
    OwnerThree.run i len disc xs s = OwnerRoutes.retire (parent i xs) (second i xs) s := by
  simp only [OwnerThree.run,disc,beq_self_eq_true,ite_true,Bind.bind,SolanaM.bind]
  cases OwnerRoutes.retire (parent i xs) (second i xs) s <;> rfl

theorem trace (r : Runtime) (now : RiskWire.Clock) (o a c : Raw) :
    OwnerFault.first (OwnerFault.checks r now OwnerClose.tag [o,a,c]) =
      if parentOK r o a then
        if Venue.Owner.isolated r o a c then
          if Venue.Owner.flat c then OwnerFault.first (OwnerClose.rules a c) else some (.custom 6012)
        else some (.custom 6005)
      else some (.custom 6006) := by
  cases empty : Venue.Owner.flat c <;>
    simp [OwnerFault.checks,OwnerClose.tag,OwnerFault.close,OwnerFault.position,OwnerFault.first,
      parentOK,empty,OwnerClose.rules]

theorem receipt {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw}
    {len : Ptr} {data : Bytes} (link : Linked s i xs r o a c len data)
    (req : Request data len disc) (init : Initialized r o a c) (now : RiskWire.Clock) :
    Matches s i xs r now o a c OwnerClose.tag (Owner.entry i s) := by
  obtain ⟨t,u,ready,silent,step⟩ := execute link req init (fun _ _ => rfl)
  have reasonEq := trace r now o a c
  rw [step]
  cases kind : parentOK r o a
  · apply failure silent
    rw [reasonEq,kind]; rfl
  rw [ite_eq_left rfl]
  cases active : Venue.Owner.isolated r o a c
  · apply failure ready.trace
    rw [reasonEq,kind,active]; rfl
  rw [ite_eq_left rfl]
  cases empty : Venue.Owner.flat c
  · apply failure ready.trace
    rw [reasonEq,kind,active,empty]; rfl
  rw [ite_eq_left rfl,route]
  have result := OwnerClose.result ready.images link.first.size link.size empty
  cases run : OwnerRoutes.retire (parent i xs) (second i xs) u with
  | err code t =>
    rw [run] at result
    apply failure (result.1.trans ready.trace)
    rw [reasonEq,kind,active,empty]
    exact result.2.1.symm
  | ok val post =>
    cases val
    rw [run] at result
    obtain ⟨x,y,closed,writes⟩ := result.2.2
    apply success (u := x) (v := y) (es := []) (by decide)
    · simp [Venue.Owner.dispatch,OwnerClose.tag,active,closed,guard]
    · exact ⟨writes.left,writes.right,fun k le h j =>
        (writes.frame k h j).trans (ready.keep k le),
        by rw [noneLogged]; exact writes.quiet.trans ready.trace⟩

theorem decisions {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw}
    {len : Ptr} {data : Bytes} (link : Linked s i xs r o a c len data)
    (req : Request data len disc) (now : RiskWire.Clock) :
    Agrees s i xs r now o a c OwnerClose.tag := by
  apply OwnerTriple.decisions (P := Initialized r o a c)
    (fun _ ok => fromProgram link req ok) _ (fun init => receipt link req init now)
  intro z ok
  have spec := (OwnerContract.close_iff ..).mp ok
  exact fromHost ((OwnerContract.child_iff ..).mpr spec.1)

end Program.OwnerCloseSpec
