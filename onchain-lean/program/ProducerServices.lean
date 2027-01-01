import ProducerCarry

namespace Program.ProducerServices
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
open ProducerRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open ProducerPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}

open ProducerFront (Prepared)
open ProducerRegistration (marginSeeds registrationSeeds)
open ProducerSeeds (regArgs)
open ProducerOpen (Credit)

abbrev balance (xs : List SerializedAccSpec) (i : Nat) := (descriptor xs i).lamports

abbrev rentContext (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (env : Governance.Env) :=
  ProducerRent.Context s (payer p xs) (margin p xs) (reg p xs) (system p xs)
    (program p xs len) (ix p xs) env (row s p xs 1) (row s p xs 4) (row s p xs 5)
    (row s p xs 8) (balance xs 4) (balance xs 5) (message s p xs len)

structure Services (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (env : Governance.Env) (addr : List Bytes → Option Key) : Prop where
  initial : ProducerFront.Input s p xs len env
  lookup : Service s (CreateMargin.args s (payer p xs) (ix p xs))
    (payer p xs) (margin p xs) (system p xs) (program p xs len) 3 1698 env
    (row s p xs 1) (row s p xs 4) (row s p xs 8) (marginSeeds (row s p xs 1) (message s p xs len))
  credit : Credit s (CreateMargin.args s (payer p xs) (ix p xs))
    (payer p xs) (margin p xs) (system p xs) (program p xs len) 3 1698 (row s p xs 4)
  first : ∀ t k, openMargin p len xs s = .ok k t →
    Call s t (payer p xs) (margin p xs) 1698 ∧ 160 ≤ t.stackSp.toNat
  secondLookup : ∀ t k, openMargin p len xs s = .ok k t →
    Service t (regArgs t (ix p xs)) (payer p xs) (reg p xs) (system p xs) (program p xs len)
      2 215 env (row s p xs 1) (row s p xs 5) (row s p xs 8) (registrationSeeds (message s p xs len))
  secondCredit : ∀ t k, openMargin p len xs s = .ok k t →
    Credit t (regArgs t (ix p xs)) (payer p xs) (reg p xs) (system p xs)
      (program p xs len) 2 215 (row s p xs 5)
  second : ∀ t u k b, openMargin p len xs s = .ok k t → openReg p len xs t = .ok b u →
    Call t u (payer p xs) (reg p xs) 215 ∧ 208 < u.stackSp.toNat ∧ u.stackSp.toNat % 8 = 0
  protocol : ∀ t u k b, openMargin p len xs s = .ok k t → openReg p len xs t = .ok b u →
    GovernLookup.protocolResult u (cfg p xs) (program p xs len) =
      addr [[99,102,103],[byte (row s p xs 2) 9]]
  domain : ∀ t u v k b, openMargin p len xs s = .ok k t → openReg p len xs t = .ok b u →
    FirmEnroll.protocol (gov p xs) (cfg p xs) (program p xs len) u = .ok () v →
    GovernLookup.domainResult v (dom p xs) (program p xs len) =
      addr [[100,111,109,97,105,110],MakerInitRule.part (row s p xs 3).data 10 2,[byte (row s p xs 3) 9]]

variable (h : Services s p len xs env addr) (many : 9 ≤ xs.length)
include h many

theorem linked (inside : i < xs.length) :
    CreateFresh.Linked s (payer p xs) (accPtr p xs i) (system p xs)
      (row s p xs 1) (row s p xs i) (row s p xs 8) (balance xs i) := by
  have a := BankTable.slot h.initial.tab (i := 1) (by omega)
  have b := BankTable.slot h.initial.tab inside
  have y := BankTable.slot h.initial.tab (i := 8) (by omega)
  exact ⟨a.info,b.info,y.info,a.signer,a.writable,b.writable,y.executable,b.executable,
    b.balance,by rw [row,BankTable.size];exact UInt64.toNat_lt _⟩

theorem rent (front : Prepared s p xs len env addr) : rentContext s p len xs env := by
  have sign := front.2.2.2.1
  have debit := front.2.2.2.2.1
  refine ⟨⟨ProducerSeeds.firstStep,ProducerSeeds.margin h.initial.room _ _,by decide,
    linked h many (by omega),sign,debit,h.lookup,h.credit⟩,?_,fun t k a => (h.first t k a).1.schedule⟩
  intro t k a
  obtain ⟨call,room⟩ := h.first t k a
  have link := ProducerCarry.linked h.initial.tab (by omega : 4 < xs.length)
    (by decide) (by decide : (1698 : Ptr).toNat ≤ 10240) h.initial.tab.below call
    (by decide : 4 < 5) (by omega) (by decide : 4 < 8) (by omega)
    (linked h many (i := 5) (by omega))
  exact ⟨ProducerSeeds.secondStep,ProducerSeeds.registration room _,by decide,link,sign,debit,
    h.secondLookup t k a,h.secondCredit t k a⟩

end Program.ProducerServices
