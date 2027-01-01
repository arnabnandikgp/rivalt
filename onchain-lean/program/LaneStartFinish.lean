import LaneStartSaved

namespace Program.LaneStartFinish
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

open LaneStartBooks (Bound Search)
open LaneStartSaved (Written)
open LaneStartRoute (check)
open LaneStartWire (Find)
variable {find : Find}

abbrev amount (v : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  v.readU64 (ix p xs+8)

abbrev count (v : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  v.readU64 (ix p xs+16)

def Terms (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (n lots : Ptr) :=
  n.toNat = read (message s p xs len) 8 8 ∧ lots.toNat = read (message s p xs len) 16 8

def Can (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (find : Find) :=
  Bound s p xs find ∧ ∃ y, LaneStartEconomics.prediction (row s p xs 4) (row s p xs 6)
    (message s p xs len) = some y

def Result (s v : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : FirmWriteRule.Runtime) (find : Find) (mb rb : UInt8) : SvmStep Unit → Prop
  | .ok _ post => ∃ n lots, Terms s p len xs n lots ∧ Bound s p xs find ∧
      Valid (row s p xs 4) (row s p xs 6) n lots ∧ Written s v post p xs rt mb rb n lots
  | .err _ post => ¬Can s p len xs find ∧ traceOf post = traceOf v

theorem can (terms : Terms s p len xs n lots) :
    Can s p len xs find ↔ Bound s p xs find ∧ Valid (row s p xs 4) (row s p xs 6) n lots := by
  simp only [Can,LaneStartEconomics.predict terms.1 terms.2]
  exact ⟨fun h => ⟨h.1,h.2.choose_spec.1⟩,fun h => ⟨h.1,_,h.2,rfl⟩⟩

include base

theorem terms (wide : 24 ≤ len.toNat) :
    Terms s p len xs (amount v p xs) (count v p xs) := by
  have im := LaneStartScope.instruction base.tab base.many base.scope
  exact ⟨read64 im 8 (by rw [message,BankWire.length];omega),
    read64 im 16 (by rw [message,BankWire.length];omega)⟩

theorem amountAfter (wide : 24 ≤ len.toNat) (fr : Changes v w p xs [6]) : amount w p xs = amount v p xs := by
  have many := base.many
  have bound := BankSetupSpace.message base.tab (i:=6) (by omega) (LaneStartFrame.small 6)
  have above := Nat.le_trans base.scope.stack (BankLayout.instruction base.tab.wire base.tab.below).1
  have same : BankFrame.same v w (ix p xs) 24 := by
    intro q l _
    apply fr.keep q (Nat.le_trans above l)
    intro i incl
    have eq : i = 6 := by simpa using incl
    subst i
    unfold LaneStartFrame.span inSpanNat data
    unfold GovernRoute.data at bound
    unfold ix at l
    omega
  have endAt := (LaneStartScope.instruction base.tab many base.scope).fits
  rw [message,BankWire.length] at endAt
  exact BankFrame.word same (by omega) 8 (by decide)

theorem assigned (lots : Ptr) :
    (∃ w, LaneStart.assign (data (budget p xs)) lots v = .ok () w ∧
      LaneStartCapacity.room (row s p xs 6) lots ∧ Changes v w p xs [6] ∧
      BytesAt w (data (budget p xs)) (record (row s p xs 6) lots).data ∧ w.stackSp = v.stackSp) ∨
    (¬LaneStartCapacity.room (row s p xs 6) lots ∧ ∃ c, LaneStart.assign (data (budget p xs)) lots v = .err c v) := by
  have many := base.many
  have im := (LaneStartScope.retained base.tab many (i:=6) (by omega) (by decide)
    (by decide) (by decide) base.scope).1.bytes
  by_cases yes : LaneStartCapacity.room (row s p xs 6) lots
  · obtain ⟨w,ok⟩ := (LaneStartCapacity.receipt im base.bs).mpr yes
    obtain ⟨_,out,level⟩ := LaneStartEconomics.budget im base.bs ok
    exact .inl ⟨_,ok,yes,single out (LaneStartEconomics.size base.bs) level,out.data,level⟩
  refine .inr ⟨yes,?_⟩
  unfold LaneStartCapacity.room at yes
  unfold budget
  rw [LaneStartCapacity.step im base.bs]
  repeat' split
  all_goals first | exact ⟨_,rfl⟩ | omega

theorem done (wide : 24 ≤ len.toNat) (rs : (row s p xs 3).data.length = 215)
    (room : 640 < v.stackSp.toNat) (aligned : v.stackSp.toNat % 8 = 0)
    (stamp : v.slot = rt.env.slot)
    (lookup : ∀ w, LaneStart.assign (data (budget p xs)) (count v p xs) v = .ok () w →
      Search s w p xs find) (mb rb : UInt8) :
    Result s v p len xs rt find mb rb (complete p xs mb rb v) := by
  let l := count v p xs
  let n := amount v p xs
  have sig := terms base wide
  have rule := can (find:=find) sig
  have readLots : loadU64 (ix p xs) 16 v = .ok l v := rfl
  rw [complete,MakerClock.bind readLots]
  rcases assigned base l with ⟨w,ok,space,fr,im,depth⟩|⟨no,c,err⟩
  · unfold data at ok
    rw [MakerClock.bind ok]
    have checked := LaneStartBooks.checked base.many base.tab base.scope fr rs (by rw [depth];omega)
      (lookup _ ok)
    cases res : LaneStartRoute.check p xs w with
    | err e x =>
      have no : ¬Bound s p xs find := by
        intro allow
        obtain ⟨z,yes⟩ := checked.iff.mpr allow
        rw [res] at yes
        contradiction
      have quiet := LaneStartQuiet.publication p xs w
      rw [res] at quiet
      simp only [Bind.bind,SolanaM.bind,res,Result]
      exact ⟨fun h => no h.1,Eq.trans quiet fr.quiet⟩
    | ok a x =>
      cases a
      have pub := checked.iff.mp ⟨_,res⟩
      have after := checked.frame _ res
      have move := after.level
      rw [depth] at move
      have total : Changes v x p xs [6] := join fr (LaneStartFrame.stack after)
      have same : amount x p xs = n := amountAfter base wide total
      have readAmount : loadU64 (ix p xs) 8 x = .ok n x := by rw [← same];rfl
      rw [MakerClock.bind res,MakerClock.bind readAmount]
      by_cases pay : LaneStartFund.ready (row s p xs 4) n
      · have valid : Valid (row s p xs 4) (row s p xs 6) n l := ⟨space,pay⟩
        have data := retain base.tab (Nat.le_trans fr.level base.scope.stack)
          (LaneStartFrame.stack (p:=p) (xs:=xs) after) (by simp) (i:=6)
          (by have := base.many;omega) (by decide) im
          (by rw [LaneStartEconomics.size base.bs];decide)
        obtain ⟨post,hit,out⟩ := LaneStartSaved.written base valid total data
          (by omega) (by omega) stamp mb rb
        rw [hit]
        exact ⟨n,l,sig,pub,valid,out⟩
      · obtain ⟨c,post,err,quiet⟩ := LaneStartSaved.failed base total pay mb rb l
        rw [err]
        exact ⟨fun h => pay (rule.mp h).2.2,quiet⟩
  · unfold data at err
    simp only [Bind.bind,SolanaM.bind,err,Result]
    exact ⟨fun h => no (rule.mp h).2.1,trivial⟩

end Program.LaneStartFinish
