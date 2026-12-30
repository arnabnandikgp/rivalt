import BankMarginDecision

namespace Program.BankCreationRent
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankSetupLedger BankSingleRent BankWire
variable {op : Op} {post : SvmState} {n : Ptr} {out : Raw} {pre next : List Raw} {coins : List Nat}

def entry (op : Op) : Engine.Entry :=
  let name := match op with
    | .protocol => "initialize_protocol"
    | .margin => "create_margin"
    | .isolated => "create_isolated_position"
    | .layout => "configure_risk_layout"
    | .signing => "initialize_signing_domain"
    | .grant => "grant_role"
    | .listing => "list_market"
    | .domain => "initialize_domain"
  ⟨encode 8 (BankCreateWire.word op).toNat,name,.creation⟩

theorem inventory (op : Op) : entry op ∈ Engine.table := by
  simp only [Engine.table,List.mem_cons]
  cases op <;> repeat' first | exact Or.inl rfl | apply Or.inr

def Projected (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (input : Engine.Inputs) (op : Op) (j : Nat) (n : Ptr) :=
  let before := records s p xs
  let prior := (List.range xs.length).map (cash xs)
  let r := CreateRent.schedule s.rent
  let bill := charge r input.env (row s p xs 0) (row s p xs j) n.toNat
  let done := Engine.dispatch input (message s p xs len) before
  let remaining := funds post (accPtr p xs 0) ::
    (((List.range (j-1)).map (fun k => cash xs (k+1))) ++ [funds post (accPtr p xs j),cash xs (j+1)])
  done.accepted = true ∧
  Rent.steps r input.env.runtime (entry op) before prior = some [bill] ∧
  Rent.finalize r input.env.runtime before prior [bill] done =
    some (if Residual r (cash xs 0) bill.cost then ⟨done,remaining,[bill.call],[bill.call]⟩
    else ⟨Engine.stop before,prior,[],[bill.call]⟩)

theorem settled (input : Engine.Inputs) (tag : Selector s p xs len op)
    (tab : Table s p xs len) (canonical : BankAlias.Canonical xs keys)
    (idx : j < xs.length) (nz : 0 < j) (zero : cash xs j = 0)
    (size : Rent.allocations (entry op).name = [(pre.length+1,n.toNat)])
    (kind : (entry op).name ≠ "initialize_domain")
    (rows : records s p xs = row s p xs 0 :: (pre ++ [row s p xs j,row s p xs (j+1)]))
    (prior : (List.range xs.length).map (cash xs) =
      cash xs 0 :: (coins ++ [cash xs j,cash xs (j+1)]))
    (middle : (List.range (j-1)).map (fun k => cash xs (k+1)) = coins)
    (stable : Stable pre next coins)
    (profile : Profile (CreateRent.schedule s.rent) input.env (row s p xs 0) (cash xs 0))
    (price : CreateRent.Supported s.rent n)
    (ready : CreateFresh.Ready (row s p xs 0) (row s p xs j) (row s p xs (j+1)) 0)
    (paid : cost s n ≤ funds s (accPtr p xs 0))
    (debit : funds post (accPtr p xs 0) = cash xs 0 - cost s n)
    (credit : funds post (accPtr p xs j) = cost s n)
    (length : out.data.length = n.toNat) (key : out.account.key = (row s p xs j).account.key)
    (prog : out.account.program = input.env.runtime.clearing)
    (dispatch : Creation.dispatch input.env (BankCreateTerms.args s p xs len) (records s p xs) =
      some (row s p xs 0 :: (next ++ [out,row s p xs (j+1)]))) :
    Projected s post p xs len input op j n := by
  have first := Nat.lt_trans nz idx
  have distinct : (row s p xs j).account.key ≠ (row s p xs 0).account.key := by
    rw [BankAlias.named canonical tab.original idx,BankAlias.named canonical tab.original first]
    exact Ne.symm ((BankAlias.distinct canonical).mp tab.original j idx 0 nz)
  have bounds := priced price
  have target : Target (CreateRent.schedule s.rent) (row s p xs 0) (row s p xs j)
      (row s p xs (j+1)) n.toNat := ⟨ready,distinct,bounds.1,bounds.2⟩
  have balance : funds s (accPtr p xs 0) = cash xs 0 := congrArg UInt64.toNat (slot tab first).balance
  rw [balance] at paid
  let z := (descriptor xs (j+1)).lamports
  have plan := BankSingleRent.plan profile target z (entry op) stable size kind
  have done := BankSingleRent.final profile target z stable length key prog paid n.toNat_lt []
  have host : Engine.dispatch input (message s p xs len) (records s p xs) =
      Engine.Report.mk true (row s p xs 0 :: (next ++ [out,row s p xs (j+1)])) [] none := by
    rw [Engine.exclusive _ _ _ (inventory op) tag.symm]
    change Engine.finish _ ((Creation.dispatch input.env (BankCreateTerms.args s p xs len) _).map _) = _
    rw [dispatch]
    rfl
  unfold Projected
  dsimp only
  rw [host,rows,prior,zero,middle,debit,credit]
  exact ⟨rfl,plan,done⟩

end Program.BankCreationRent
