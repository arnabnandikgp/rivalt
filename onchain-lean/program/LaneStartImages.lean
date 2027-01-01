import LaneStartStore

namespace Program.LaneStartImages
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

structure Images (s z : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (mb rb : UInt8) (n lots : Ptr) : Prop where
  root : BytesAt z (data (margin p xs)) (writeMargin (row s p xs 4) (model s p xs n lots)).data
  limit : BytesAt z (data (budget p xs)) (record (row s p xs 6) lots).data
  pos : BytesAt z (data (position p xs)) (ip s p xs mb n)
  dest : BytesAt z (data (lane p xs)) (cap s p xs rb lots)

abbrev ids : List Nat := [6,4,7,7,8]

def logs (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (rt : FirmWriteRule.Runtime) (rb : UInt8) (n lots : Ptr) :=
  LaneStartWire.logs rt.env.slot (row s p xs 4) (row s p xs 6) (row s p xs 7)
    (allocated rt (row s p xs 8) (cap s p xs rb lots)) (model s p xs n lots)

include base valid

theorem steps (before : Changes v w p xs [6])
    (capacity : BytesAt w (data (budget p xs)) (record (row s p xs 6) lots).data)
    (mb rb : UInt8) :
    ∃ z, (do
      LaneStart.fund (margin p xs) (position p xs) n
      LaneStartStore.store p xs mb rb lots : SolanaM Unit) w = .ok () z ∧
      Changes v z p xs ids ∧ Images s z p xs mb rb n lots ∧ z.stackSp = w.stackSp := by
  have many := base.many
  have ms := (LaneStartFields.margin (hit valid) base.ms).1
  have bs := LaneStartEconomics.size (lots:=lots) base.bs
  have im := LaneStartStore.ready base before
  rcases LaneStartEconomics.funded (b:=row s p xs 6) (lots:=lots) (n:=n) im base.ms with
    ⟨_,x,ok,out⟩|⟨no,_⟩
  · have level := LaneStartLevel.fund _ _ _ _ _ _ ok
    have paid := pair (i:=4) (j:=7) out ms (LaneStartPosition.size n.toNat) level
    obtain ⟨z,done,wr,pos,dst,depth⟩ := LaneStartStore.both base (join before paid) out.right mb rb lots
    have xlow := Nat.le_trans paid.level (Nat.le_trans before.level base.scope.stack)
    have wlow := Nat.le_trans before.level base.scope.stack
    have m := retain base.tab xlow wr (by simp;omega) (i:=4) (by omega) (by decide) out.left
      (by rw [ms];decide)
    have b := retain base.tab wlow (join paid wr) (by simp;omega) (i:=6) (by omega) (by decide) capacity
      (by rw [bs];decide)
    exact ⟨z,by rw [MakerClock.bind ok];exact done,join (join before paid) wr,
      ⟨m,b,pos,dst⟩,depth.trans level⟩
  · exact False.elim (no valid.2)

omit valid in
theorem inputs (fr : Changes v z p xs ids) (out : Images s z p xs mb rb n lots)
    (room : 464 < z.stackSp.toNat) (aligned : z.stackSp.toNat % 8 = 0) (rt : FirmWriteRule.Runtime) :
    LaneStartEvents.Inputs z rt (data (budget p xs)) (margin p xs) (lane p xs) (position p xs)
      (row s p xs 6) (row s p xs 4) (row s p xs 3) (row s p xs 5) (row s p xs 7)
      (row s p xs 8) (row s p xs 11) (row s p xs 12) mb rb (model s p xs n lots) := by
  have many := base.many
  have tab := base.tab
  have low := Nat.le_trans fr.level base.scope.stack
  have all : ∀ i ∈ ids, i < xs.length := by simp [ids];omega
  have keys (i : Nat) (hi : i < xs.length) := carried tab many hi base.scope fr all
  have diff : margin p xs ≠ position p xs := by
    have sep := BankSetupSpace.separate tab (by decide : 4 < 7) (by omega) (by decide : 1 ≤ 10240)
    unfold GovernRoute.data at sep
    intro eq
    unfold margin position at eq
    rw [eq] at sep
    omega
  refine ⟨⟨room,Nat.le_trans low tab.below,aligned,diff,base.ms,base.ks,
    keys 4 (by omega),keys 7 (by omega),source tab low (i:=4) (by omega) out.root,
    source tab low (i:=7) (by omega) out.pos⟩,base.bs,keys 8 (by omega),
    source tab low (i:=6) (by omega) out.limit,source tab low (i:=8) (by omega) out.dest⟩

end Program.LaneStartImages
