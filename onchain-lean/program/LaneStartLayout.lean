import LaneStartFrame

namespace Program.LaneStartLayout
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

open LaneStartFront (Prepared Full)
open LaneStartServices (Services rent)
open LaneStartScope (Scope retained later together)
open LaneStartWire (identities)
variable (h : Services s p len xs env addr) (many : 14 ≤ xs.length)
    (front : Prepared s p xs len env addr)
    (a : openPos p len xs s = .ok mb t) (b : openLane p len xs t = .ok rb u)

open MakerDynamic (data name)
open FundBuffer (Source)
open Governance (asBytes)
open LaneStartFrame (Changes)
open LaneStartScope (Away)
variable {ids : List Nat}

theorem safeKey (tab : Table s p xs len) (idx : i < xs.length) (who : 1 < xs.length)
    (dst : j < xs.length) {size : Ptr} (small : size.toNat ≤ 10240)
    (x : Ptr) (left : (name (accPtr p xs i)).toNat ≤ x.toNat)
    (right : x.toNat < (name (accPtr p xs i)).toNat+32) :
    Outside (payer p xs) (accPtr p xs j) size x := by
  have key := (BankCreationCarry.slot tab idx).key
  have own := (BankCreationCarry.slot tab dst).owner
  have coin := (BankCreationCarry.slot tab who).funds
  unfold name at left right
  unfold Outside payer inSpanNat
  constructor
  · by_cases le : i ≤ 1
    · have := BankRegion.order tab le (by omega);omega
    · have := BankSetupSpace.boundary tab (i:=1) (by omega) idx (by decide : 0 ≤ 10240)
      have d := (BankCreationCarry.slot tab who).data
      unfold GovernRoute.data at *
      omega
  · by_cases le : i ≤ j
    · have := BankRegion.order tab le (by omega);omega
    · have sep := BankSetupSpace.boundary tab (i:=j) (by omega) idx small
      have d := (BankCreationCarry.slot tab dst).data
      unfold GovernRoute.data at sep
      omega

theorem address (tab : Table s p xs len) (size : 14 ≤ xs.length) (idx : i < xs.length)
    (before : Scope s v p xs) :
    Address.Stored v (name (accPtr p xs i)) (row s p xs i).account.key := by
  have a := (BankTable.slot tab idx).info.address
  refine ⟨Nat.le_trans before.stack a.above,BankFundMeta.keep a.bytes ?_⟩
  rw [width]
  intro x l r
  exact before.keep x (Nat.le_trans a.above l)
    ⟨safeKey tab idx (by omega) (by omega) (by decide) x l r,
      safeKey tab idx (by omega) (by omega) (by decide) x l r⟩

theorem carried (tab : Table s p xs len) (size : 14 ≤ xs.length) (idx : i < xs.length)
    (before : Scope s v p xs) (fr : Changes v w p xs ids) (inside : ∀ j ∈ ids, j < xs.length) :
    Source w (name (accPtr p xs i)) (asBytes (row s p xs i).account.key) := by
  have a := address tab size idx before
  exact ⟨LaneStartFrame.key tab before.stack fr inside idx a.bytes (width ..),
    Nat.le_trans fr.level a.above⟩

include h many a b front

theorem blank (fr : Frame u v 512) :
    BytesAt v (data (position p xs)) (Creation.zeros 157) ∧
    BytesAt v (data (lane p xs)) (Creation.zeros 191) := by
  have tab := h.initial.tab
  have ctx := LaneStartServices.rent h many front
  have ma := (LaneStartRent.charge ctx a).2.zero
  have rb := (LaneStartRent.chargeBoth ctx a b).2.zero
  have low := tab.below
  have act := (h.first t mb a).1.stack
  have call := (h.second t u mb _ a b).1
  have next := call.stack
  have pos := BankCreationCarry.slot tab (i := 7) (by omega)
  have dest := BankCreationCarry.slot tab (i := 8) (by omega)
  have f := pos.low
  have g := dest.low
  have off := pos.data
  have here := dest.data
  have own := dest.owner
  have sep := BankSetupSpace.boundary tab (by decide : 7 < 8) (by omega) (by decide : 157 ≤ 10240)
  unfold GovernRoute.data at sep
  have m : BytesAt u (data (position p xs)) (Creation.zeros 157) :=
    BankSetupMap.read call ma (by unfold data position;omega)
      (BankSetupSpace.before tab (by decide : 1 ≤ 7) (by omega))
      (by rw [Creation.zeros,List.length_replicate];change
            (AccountView.dataPtr (accPtr p xs 7)).toNat + 157 ≤
              (AccountView.ownerPtr (accPtr p xs 8)).toNat;omega)
  exact ⟨ProducerLayout.keep fr m (by unfold data position;omega),ProducerLayout.keep fr rb (by unfold data lane;omega)⟩

end Program.LaneStartLayout
