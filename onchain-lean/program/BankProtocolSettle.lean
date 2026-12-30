import BankProtocolTrial

namespace Program.BankProtocolSettle
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankProtocolStart BankProtocolDecision BankWire CreateProtocol BankSetupLedger

def Projected (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (input : Engine.Inputs) :=
  let a := row s p xs
  let r := CreateRent.schedule s.rent
  let amt := cash xs 0
  let sys := cash xs 2
  let before := records s p xs
  let prior := [amt,cash xs 1,sys]
  let bill := CreateSettle.request r input.env (a 0) (a 1)
  let out := BankRegWrite.image s post p xs 1 42
  let report := Engine.dispatch input (message s p xs len) before
  report = CreateSettle.report (a 0) out (a 2) ∧
  Rent.steps r input.env.runtime CreateSettle.op before prior = some [bill] ∧
  Rent.finalize r input.env.runtime before prior [bill] report =
    some (if funds post (accPtr p xs 0) = 0 ∨ r.base ≤ funds post (accPtr p xs 0) then
      CreateSettle.confirmed r input.env (a 0) (a 1) (a 2) out amt sys
    else CreateSettle.refused r input.env (a 0) (a 1) (a 2) amt sys)

theorem inventory : CreateSettle.op ∈ Engine.table := by
  simp only [Engine.table,List.mem_cons]
  repeat' first | exact Or.inl trivial | apply Or.inr

theorem settled (input : Engine.Inputs) (h : Context s p xs len input.env keys)
    (profile : Profile (CreateRent.schedule s.rent) input.env (row s p xs 0) (cash xs 0))
    (price : CreateRent.Supported s.rent 42)
    (ok : CreateWire.entry p s = .ok () t) : Projected s t p xs len input := by
  have sh := BankProtocolStart.required h ok
  have cnt : xs.length = 3 := sh.1.1
  have tab := table h sh
  have idx : 1 < xs.length := by omega
  have payer : funds s (accPtr p xs 0) = cash xs 0 :=
    congrArg UInt64.toNat (slot tab (by omega : 0 < xs.length)).balance
  have empty : cash xs 1 = 0 := congrArg UInt64.toNat sh.2.2
  have diff : (row s p xs 1).account.key ≠ (row s p xs 0).account.key := by
    rw [BankAlias.named h.canonical (unique sh) idx,
      BankAlias.named h.canonical (unique sh) (by omega : 0 < xs.length)]
    exact Ne.symm ((BankAlias.distinct h.canonical).mp (unique sh) 1 idx 0 (by decide))
  have costRange := priced price
  have env : CreateSettle.Profile (CreateRent.schedule s.rent) input.env
      (row s p xs 0) (row s p xs 1) (row s p xs 2) (cash xs 0) (cash xs 2) :=
    ⟨profile.payer,profile.ordinary,profile.empty,diff,profile.clearing,profile.token,
      UInt64.toNat_lt _,UInt64.toNat_lt _,profile.exempt,costRange.1,costRange.2⟩
  obtain ⟨call,_,writes⟩ := output h ok
  rw [canonical h.tag,rows s p sh] at call
  have paid := ((decision h).mp ⟨t,ok⟩).2.2.1
  have debit := (CreateSettle.balances writes (before tab (Nat.zero_le 1) idx)
    (before tab (Nat.le_refl 1) idx) paid).1
  rw [payer] at debit paid
  have plan := CreateSettle.plan env ((host ..).mp call).1
  have done := CreateSettle.result env call
  have dispatch : Engine.dispatch input (message s p xs len) (records s p xs) =
      CreateSettle.report (row s p xs 0) (BankRegWrite.image s t p xs 1 42) (row s p xs 2) := by
    rw [Engine.exclusive _ _ _ inventory h.tag.symm,rows s p sh]
    change Engine.finish _ ((Creation.dispatch input.env (Creation.arguments (message s p xs len)) _).map _) = _
    rw [canonical h.tag,call]
    rfl
  unfold Projected
  dsimp only
  rw [dispatch,rows s p sh,empty,debit]
  refine ⟨rfl,plan,?_⟩
  rw [done]
  change Rent.minimum (CreateRent.schedule s.rent) 42 ≤ cash xs 0 at paid
  unfold cost
  simp only [show (42:Ptr).toNat = 42 by rfl]
  split <;> split <;> first | rfl | omega

end Program.BankProtocolSettle
