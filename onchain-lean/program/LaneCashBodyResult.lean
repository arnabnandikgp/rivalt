import LaneCashAccounted

namespace Program.LaneCashBodyResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts terms)
open LaneCashPlan (Plan)
open LaneCashHost (clearing attempt revert)
open CollectSequence (refused)
open CollectPoolLocator (Layout)
open LaneCashEvents (first)
open LaneCashThrough (Refused)
open AccountView (dataPtr keyPtr)
open LaneCashSample (Message amountWord)
open LaneCashEndInput (Extra)
open LaneCashChain (Services)
open LaneCashReceipt (Allowed)
open LaneCashAccounted (RequestAt Result prepared noPlan)
variable {s u z : SvmState} {ctx r layout b ix : Ptr} {a : Accounts} {rows : List Raw} {msg : Bytes}
    {D : Layout} {plan : Plan} {out : Venue.Tick.Change} {ma pos lane : Ptr}
    {rt : LaneCashHost.Runtime}

theorem congr {x y : SolanaM Unit} (eq : x z = y z)
    (h : Result D z ctx ma pos lane r a rows rt msg y) :
    Result D z ctx ma pos lane r a rows rt msg x := by
  unfold Result Refused at *
  rw [eq]
  exact h

theorem decision (h : LaneCashChain.Input D z ctx (dataPtr ma) (dataPtr pos) r layout
      (keyPtr pos) a rows (clearing rt)) (im : Message z ix msg)
    (more : Extra z ma pos lane b r a) (request : RequestAt rt a rows msg)
    (clock : z.slot.toNat = rt.venue.clock.slot)
    (svc : Services D z ctx (dataPtr ma) (dataPtr pos) (dataPtr lane) b r
      (amountWord msg) layout a rows rt.venue (terms msg)) :
    Result D z ctx ma pos lane r a rows rt msg (LaneCashBody.run ctx ma pos lane b r layout ix 0) := by
  apply congr (LaneCashBody.actual h im svc)
  rcases LaneCashChain.decision h svc (LaneCashSample.value im) with
    ⟨plan,out,s,op,paid⟩|⟨bad,code,s,op,tr⟩|⟨plan,prior,ok,rev,missing,code,s,op,tr⟩
  · exact LaneCashAccounted.finish h im more request clock op paid
  · exact Or.inr ⟨[],by rw [attempt,noPlan request bad],code,s,refused op _,
      by rw [OwnerTriple.noneLogged];exact tr⟩
  · have ready := (prepared request).mpr ⟨prior,ok,rev⟩
    exact Or.inr ⟨first a plan,by simp only [attempt,ready,missing],code,s,refused op _,tr⟩

theorem iff_allowed {op : SolanaM Unit} (result : Result D z ctx ma pos lane r a rows rt msg op) :
    (∃ u, op z = .ok () u) ↔ ∃ plan out, Allowed rt a rows msg plan out := by
  rcases result with ⟨plan,out,u,ok,run,_⟩|⟨events,undo,code,u,fail,_⟩
  · exact iff_of_true ⟨u,run⟩ ⟨plan,out,ok⟩
  · rw [← LaneCashReceipt.decision,undo,fail]
    simp [revert]

end Program.LaneCashBodyResult
