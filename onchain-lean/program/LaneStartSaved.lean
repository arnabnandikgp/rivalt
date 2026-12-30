import LaneStartImages

namespace Program.LaneStartSaved
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open MakerRoute (num countEq)
open CreateBank (funds)
open FirmEnrollOpen (runtime)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {env : Governance.Env} {addr : List Bytes → Option Key} {keys : Nat → Key}
    {mb rb : UInt8}
open LaneStartRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open LaneStartPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}

open LaneStartFrame (Changes join single pair retain source)
open LaneStartScope (Scope)
open LaneStartLayout (carried)
open MakerDynamic (data name)
open FundBuffer (Source)
open LaneStartWire (positionData laneData)
open LaneEndWire (writeBudget writeMargin)
open LaneStartEconomics (plan Valid)
open LaneEndRule (State)
variable {n lots : Ptr} {x y z : SvmState} {rt : FirmWriteRule.Runtime}
open LaneStartStore (Base model ip cap widths)
open LaneStartCapacity (record)
open LaneStartEconomics (hit)
open ProducerRegistration (allocated)
variable (base : Base s v p len xs)
    (valid : Valid (row s p xs 4) (row s p xs 6) n lots)

open LaneStartImages (Images logs ids)
structure Written (s v post : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (rt : FirmWriteRule.Runtime) (mb rb : UInt8) (n lots : Ptr) : Prop where
  images : Images s post p xs mb rb n lots
  keep : ∀ q, v.stackSp.toNat ≤ q.toNat →
    (∀ i ∈ ids, ¬LaneStartFrame.span p xs i q) → post.mem q = v.mem q
  events : traceOf post = traceOf (OwnerTriple.logged v (logs s p xs rt rb n lots))

theorem same (ev : List Bytes) (quiet : traceOf z = traceOf v) :
    traceOf (OwnerTriple.logged z ev) = traceOf (OwnerTriple.logged v ev) := by
  simp only [traceOf,Prod.mk.injEq] at quiet
  simp only [OwnerTriple.logged,traceOf,Prod.mk.injEq]
  grind

theorem parts : save p xs mb rb n lots = (do
    LaneStart.fund (margin p xs) (position p xs) n
    LaneStartStore.store p xs mb rb lots
    LaneStartEvents.finish (data (budget p xs)) (margin p xs) (lane p xs) (position p xs) n
    : SolanaM Unit) := by
  simp only [save,LaneStartStore.store,GovernRole.assoc]

variable (before : Changes v w p xs [6])
include base before

theorem failed (no : ¬LaneStartFund.ready (row s p xs 4) n) (mb rb : UInt8) (lots : Ptr) :
    ∃ c post, save p xs mb rb n lots w = .err c post ∧ traceOf post = traceOf v := by
  rcases LaneStartEconomics.funded (b:=row s p xs 6) (lots:=lots) (n:=n)
    (LaneStartStore.ready base before) base.ms with ⟨yes,_⟩ | ⟨_,c,post,err,quiet⟩
  · exact False.elim (no yes)
  · exact ⟨c,post,by simp only [save,Bind.bind,SolanaM.bind,err],quiet.trans before.quiet⟩

include valid

theorem written (capacity : BytesAt w (data (budget p xs)) (record (row s p xs 6) lots).data)
    (room : 464 < w.stackSp.toNat) (aligned : w.stackSp.toNat % 8 = 0)
    (stamp : v.slot = rt.env.slot) (mb rb : UInt8) :
    ∃ post, save p xs mb rb n lots w = .ok () post ∧ Written s v post p xs rt mb rb n lots := by
  obtain ⟨z,ok,fr,out,depth⟩ := LaneStartImages.steps base valid before capacity mb rb
  have inputs := LaneStartImages.inputs base fr out (by rw [depth];exact room)
    (by rw [depth];exact aligned) rt
  have time : z.slot = rt.env.slot := (congrArg (fun a => a.2.1) fr.quiet).trans stamp
  obtain ⟨post,done,tr,mem⟩ := LaneStartEvents.ordered (n:=n) (hit valid) inputs rfl
  rw [time] at tr
  refine ⟨post,?_,⟨?_,?_,?_,?_⟩,?_,tr.trans (same _ fr.quiet)⟩
  · rw [parts,← GovernRole.assoc,MakerClock.bind ok]
    exact done
  · exact OwnerScratch.keepInput out.root inputs.ready.margin.above mem
  · exact OwnerScratch.keepInput out.limit inputs.capacity.above mem
  · exact OwnerScratch.keepInput out.pos inputs.ready.account.above mem
  · exact OwnerScratch.keepInput out.dest inputs.fresh.above mem
  · exact fun q hi safe => (mem.keep q (Nat.le_trans fr.level hi)).trans (fr.keep q hi safe)

end Program.LaneStartSaved
