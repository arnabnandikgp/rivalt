import LaneStartFront
import ProducerScope

namespace Program.LaneStartServices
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
open LaneStartWire (positionSeeds laneSeeds)
open LaneStartSeeds (posArgs laneArgs)
open ProducerOpen (Credit)
open ProducerServices (balance)

abbrev rentContext (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (env : Governance.Env) :=
  LaneStartRent.Context s (payer p xs) (position p xs) (lane p xs) (system p xs)
    (program p xs len) (margin p xs) (reg p xs) (market p xs) env
    (row s p xs 1) (row s p xs 7) (row s p xs 8) (row s p xs 13)
    (balance xs 7) (balance xs 8) (row s p xs 4) (row s p xs 5) (row s p xs 3)

structure Services (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (env : Governance.Env) (addr : List Bytes → Option Key) : Prop where
  initial : ProducerFront.Input s p xs len env
  lookup : Service s (posArgs s (margin p xs) (market p xs))
    (payer p xs) (position p xs) (system p xs) (program p xs len) 4 157 env
    (row s p xs 1) (row s p xs 7) (row s p xs 13) (positionSeeds (row s p xs 4) (row s p xs 5))
  credit : Credit s (posArgs s (margin p xs) (market p xs))
    (payer p xs) (position p xs) (system p xs) (program p xs len) 4 157 (row s p xs 7)
  first : ∀ t k, openPos p len xs s = .ok k t →
    Call s t (payer p xs) (position p xs) 157 ∧ 160 ≤ t.stackSp.toNat
  secondLookup : ∀ t k, openPos p len xs s = .ok k t →
    Service t (laneArgs t (reg p xs) (market p xs)) (payer p xs) (lane p xs) (system p xs) (program p xs len)
      4 191 env (row s p xs 1) (row s p xs 8) (row s p xs 13) (laneSeeds (row s p xs 3) (row s p xs 5))
  secondCredit : ∀ t k, openPos p len xs s = .ok k t →
    Credit t (laneArgs t (reg p xs) (market p xs)) (payer p xs) (lane p xs) (system p xs)
      (program p xs len) 4 191 (row s p xs 8)
  second : ∀ t u k b, openPos p len xs s = .ok k t → openLane p len xs t = .ok b u →
    Call t u (payer p xs) (lane p xs) 191 ∧ 1160 < u.stackSp.toNat ∧ u.stackSp.toNat % 8 = 0
  protocol : ∀ t u k b, openPos p len xs s = .ok k t → openLane p len xs t = .ok b u →
    GovernLookup.protocolResult u (cfg p xs) (program p xs len) =
      addr [[99,102,103],[byte (row s p xs 2) 9]]

variable (h : Services s p len xs env addr) (many : 14 ≤ xs.length)
include h many

theorem linked (inside : i < xs.length) :
    CreateFresh.Linked s (payer p xs) (accPtr p xs i) (system p xs)
      (row s p xs 1) (row s p xs i) (row s p xs 13) (balance xs i) := by
  have a := BankTable.slot h.initial.tab (i := 1) (by omega)
  have b := BankTable.slot h.initial.tab inside
  have y := BankTable.slot h.initial.tab (i := 13) (by omega)
  exact ⟨a.info,b.info,y.info,a.signer,a.writable,b.writable,y.executable,b.executable,
    b.balance,by rw [row,BankTable.size];exact UInt64.toNat_lt _⟩

theorem rent (front : Prepared s p xs len env addr) : rentContext s p len xs env := by
  have sign := front.2.2.1
  have debit := front.2.2.2.1
  refine ⟨⟨LaneStartSeeds.firstStep,LaneStartSeeds.position h.initial.room _ _,by decide,
    linked h many (by omega),sign,debit,h.lookup,h.credit⟩,?_,fun t k a => (h.first t k a).1.schedule⟩
  intro t k a
  obtain ⟨call,room⟩ := h.first t k a
  have link := ProducerCarry.linked h.initial.tab (by omega : 7 < xs.length)
    (by decide) (by decide : (157 : Ptr).toNat ≤ 10240) h.initial.tab.below call
    (by decide : 7 < 8) (by omega) (by decide : 7 < 13) (by omega)
    (linked h many (i := 8) (by omega))
  exact ⟨LaneStartSeeds.secondStep,LaneStartSeeds.lane room _ _,by decide,link,sign,debit,
    h.secondLookup t k a,h.secondCredit t k a⟩

end Program.LaneStartServices
