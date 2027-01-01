import LaneStartBooks

namespace Program.LaneStartStore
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

structure Base (s v : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) : Prop where
  tab : Table s p xs len
  many : 14 ≤ xs.length
  scope : Scope s v p xs
  ms : (row s p xs 4).data.length = 1698
  ks : (row s p xs 5).data.length = 83
  bs : (row s p xs 6).data.length = 76
  pos : BytesAt v (data (position p xs)) (Creation.zeros 157)
  dest : BytesAt v (data (lane p xs)) (Creation.zeros 191)

abbrev model (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (n lots : Ptr) :=
  plan (row s p xs 4) (row s p xs 6) n lots

abbrev ip (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (mb : UInt8) (n : Ptr) :=
  positionData (row s p xs 4) (row s p xs 5) mb n.toNat

abbrev cap (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (rb : UInt8) (lots : Ptr) :=
  laneData (row s p xs 3) (row s p xs 5) (row s p xs 7)
    (row s p xs 11) (row s p xs 12) rb lots.toNat

def store (p : Ptr) (xs : List SerializedAccSpec) (mb rb : UInt8) (lots : Ptr) : SolanaM Unit := do
  LaneStart.positionData (margin p xs) (market p xs) (position p xs) mb
  LaneStart.laneData (reg p xs) (position p xs) (lane p xs) (book p xs) (price p xs) lots rb

theorem field {m k : Raw} (wide : k.data.length = 83) :
    ((positionData m k mb n.toNat).drop 53).take 4 = Governance.field k 42 4 := by
  have tag : LaneEndWire.isoTag.length = 8 := rfl
  have a : (Governance.field k 42 4).length = 4 := by simp [Governance.field,wide]
  generalize eq : Governance.field k 42 4 = mid at a
  unfold positionData
  rw [eq]
  simp (disch := simp [tag,width,a]) [List.drop_append,List.drop_eq_nil_of_le,
    Governance.asBytes,width,tag]

theorem apart (tab : Table s p xs len) (idx : j < xs.length) (order : i < j)
    (off : Nat) (small : off+4 ≤ 10240) :
    (data (accPtr p xs i)+UInt64.ofNat off).toNat+4 ≤ (data (accPtr p xs j)).toNat := by
  have sep := BankSetupSpace.separate tab order idx small
  unfold GovernRoute.data at sep
  have top := (AccountView.dataPtr (accPtr p xs j)).toNat_lt
  unfold data
  rw [u64_add_ofNat_toNat_noWrap (by omega)]
  omega

variable (base : Base s v p len xs)
include base

theorem widths (mb rb : UInt8) (n lots : Ptr) :
    (ip s p xs mb n).length = 157 ∧ (cap s p xs rb lots).length = 191 :=
  LaneStartEffect.lengths base.ks _ _ _ _ _ mb rb n.toNat lots.toNat

theorem ready (fr : Changes v w p xs [6]) :
    OwnerDual.Both w w (data (margin p xs)) (data (position p xs))
      (row s p xs 4).data (Creation.zeros 157) := by
  have tab := base.tab
  have many := base.many
  have m := (LaneStartScope.retained tab many (i:=4) (by omega) (by decide)
    (by decide) (by decide) base.scope).1.bytes
  exact OwnerDual.start (retain tab base.scope.stack fr (by simp;omega) (i:=4) (by omega) (by decide) m (by rw [base.ms];decide))
    (retain tab base.scope.stack fr (by simp;omega) (i:=7) (by omega) (by decide) base.pos (by rw [Creation.zeros,List.length_replicate];decide))
    (BankSetupSpace.separate tab (by decide : 4 < 7) (by omega) (by rw [base.ms];decide))

theorem first (fr : Changes v x p xs [6,4,7])
    (paid : BytesAt x (data (position p xs)) (LaneStartPosition.funded n.toNat)) (mb : UInt8) :
    ∃ y, LaneStart.positionData (margin p xs) (market p xs) (position p xs) mb x = .ok () y ∧
      Changes x y p xs [7] ∧ BytesAt y (data (position p xs)) (ip s p xs mb n) ∧ y.stackSp = x.stackSp := by
  have tab := base.tab
  have many := base.many
  have mid := (LaneStartScope.retained tab many (i:=5) (by omega) (by decide)
    (by decide) (by decide) base.scope).1.bytes
  have all : ∀ i ∈ [6,4,7], i < xs.length := by simp;omega
  have live := retain tab base.scope.stack fr all (i:=5) (by omega) (by decide) mid (by rw [base.ks];decide)
  have held := source tab (Nat.le_trans fr.level base.scope.stack) (i:=5) (by omega) live
  have key := carried tab many (i:=4) (by omega) base.scope fr all
  obtain ⟨y,hit,out⟩ := LaneStartPosition.written (m:=row s p xs 4) paid key.image
    (held.part 42 4 (by rw [base.ks];decide)).image base.ks
    (.inr (BankSetupSpace.key tab (by decide : 4 ≤ 7) (by omega)))
    (.inr (apart tab (by omega) (by decide : 5 < 7) 42 (by decide))) mb
  have level := LaneStartLevel.position _ _ _ _ _ _ _ hit
  exact ⟨y,hit,single (i:=7) out (widths base mb 0 n 0).1 level,out.data,level⟩

theorem second (fr : Changes v y p xs [6,4,7,7])
    (im : BytesAt y (data (position p xs)) (ip s p xs mb n)) (rb : UInt8) (lots : Ptr) :
    ∃ z, LaneStart.laneData (reg p xs) (position p xs) (lane p xs) (book p xs) (price p xs) lots rb y =
      .ok () z ∧ Changes y z p xs [8] ∧ BytesAt z (data (lane p xs)) (cap s p xs rb lots) ∧
      z.stackSp = y.stackSp := by
  have tab := base.tab
  have many := base.many
  have all : ∀ i ∈ [6,4,7,7], i < xs.length := by simp;omega
  have empty := retain tab base.scope.stack fr all (i:=8) (by omega) (by decide) base.dest
    (by rw [Creation.zeros,List.length_replicate];decide)
  have held := source tab (Nat.le_trans fr.level base.scope.stack) (i:=7) (by omega) im
  have slice := (held.part 53 4 (by rw [(widths base mb rb n lots).1];decide)).image
  unfold ip at slice
  rw [field base.ks] at slice
  have k (i : Nat) (idx : i < xs.length) := (carried tab many idx base.scope fr all).image
  obtain ⟨z,hit,out⟩ := LaneStartWrite.written (r:=row s p xs 3) (ip:=row s p xs 7)
    (b:=row s p xs 11) (a:=row s p xs 12) (lots:=lots) empty slice base.ks
    (k 3 (by omega)) (k 7 (by omega)) (k 11 (by omega)) (k 12 (by omega))
    (.inr (BankSetupSpace.key tab (by decide : 3 ≤ 8) (by omega)))
    (.inr (apart tab (by omega) (by decide : 7 < 8) 53 (by decide)))
    (.inr (BankSetupSpace.key tab (by decide : 7 ≤ 8) (by omega)))
    (ProducerLayout.left tab (by decide : 8 < 11) (by omega) (by decide))
    (ProducerLayout.left tab (by decide : 8 < 12) (by omega) (by decide)) rb
  have level := LaneStartLevel.lane _ _ _ _ _ _ _ _ _ _ hit
  exact ⟨z,hit,single (i:=8) out (widths base mb rb n lots).2 level,out.data,level⟩

theorem both (fr : Changes v x p xs [6,4,7])
    (paid : BytesAt x (data (position p xs)) (LaneStartPosition.funded n.toNat))
    (mb rb : UInt8) (lots : Ptr) :
    ∃ z, store p xs mb rb lots x = .ok () z ∧ Changes x z p xs [7,8] ∧
      BytesAt z (data (position p xs)) (ip s p xs mb n) ∧
      BytesAt z (data (lane p xs)) (cap s p xs rb lots) ∧ z.stackSp = x.stackSp := by
  obtain ⟨y,one,c,pos,sy⟩ := first base fr paid mb
  obtain ⟨z,two,d,dst,sz⟩ := second base (join fr c) pos rb lots
  have many := base.many
  have low := Nat.le_trans c.level (Nat.le_trans fr.level base.scope.stack)
  refine ⟨z,by rw [store,MakerClock.bind one];exact two,join c d,?_,dst,sz.trans sy⟩
  exact retain base.tab low d (by simp;omega) (i:=7) (by omega) (by decide) pos
    (by rw [(widths base mb rb n lots).1];decide)

end Program.LaneStartStore
