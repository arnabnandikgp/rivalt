import BankRiskSigned

namespace Program.BankSetupLedger
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open CreateBank BankSetupWire
variable {o a sys out : Raw} {r : Rent.Schedule} {width : Nat}

abbrev cash (xs : List SerializedAccSpec) (i : Nat) := (descriptor xs i).lamports.toNat
def charge (r : Rent.Schedule) (e : Env) (o a : Raw) (width : Nat) : Rent.Step :=
  ⟨Rent.minimum r width,⟨0,[o.account.key,a.account.key],
    encode 4 0 ++ encode 8 (Rent.minimum r width) ++ encode 8 width ++ asBytes e.runtime.clearing⟩⟩

structure Profile (r : Rent.Schedule) (e : Env) (o : Raw) (amount : Nat) : Prop where
  payer : o.account.program = 0
  empty : o.data = []
  ordinary : o.executable = false
  exempt : r.base ≤ amount
  clearing : e.runtime.clearing ≠ 0
  token : e.runtime.clearing ≠ e.runtime.token

structure Target (r : Rent.Schedule) (o a sys : Raw) (width : Nat) : Prop where
  ready : CreateFresh.Ready o a sys 0
  distinct : a.account.key ≠ o.account.key
  price : 0 < Rent.minimum r width
  bounded : Rent.minimum r width < 2^64

theorem priced {size : Ptr} (ok : CreateRent.Supported s.rent size) :
    0 < cost s size ∧ cost s size < 2^64 := by
  have pos : 0 < s.rent.lamportsPerByteYear.toNat := UInt64.lt_iff_toNat_lt.mp ok.2.1
  have h := (CreateRent.amount ok).2
  constructor
  · unfold cost Rent.minimum CreateRent.schedule
    exact Nat.add_pos_left (Nat.mul_pos (by decide) pos) _
  · unfold cost
    rw [← h.1]
    exact Nat.lt_trans h.2 (by decide)

theorem attempted (r : Rent.Schedule) (rt : CashAccounts.Runtime) (before : List Raw)
    (amount : Nat) (rest : List Nat) (ss : List Rent.Step) (report : Engine.Report)
    (no : report.accepted = false) :
    Rent.finalize r rt before (amount::rest) ss report =
      some ⟨Engine.stop before,amount::rest,[],(Rent.attempt amount ss).2⟩ :=
  Rent.rollback r rt before amount rest ss report (.inr (.inl no))

abbrev Residual (r : Rent.Schedule) (amount debit : Nat) :=
  amount = debit ∨ debit + r.base ≤ amount

theorem success {amount : Nat} {before : List Raw} {rest : List Nat} {ss : List Rent.Step}
    {report : Engine.Report} {ret : List Nat} {rt : CashAccounts.Runtime}
    (yes : report.accepted = true)
    (positive : 0 < (ss.map Rent.Step.cost).sum)
    (paid : (ss.map Rent.Step.cost).sum ≤ amount)
    (settle : Rent.settle r rt before report.post (amount::rest) =
      some ((amount-(ss.map Rent.Step.cost).sum)::ret,ss.map Rent.Step.call)) :
    Rent.finalize r rt before (amount::rest) ss report =
      some (if Residual r amount (ss.map Rent.Step.cost).sum then
        ⟨report,(amount-(ss.map Rent.Step.cost).sum)::ret,ss.map Rent.Step.call,ss.map Rent.Step.call⟩
      else ⟨Engine.stop before,amount::rest,[],ss.map Rent.Step.call⟩) := by
  have funded := (Rent.enough amount ss).mpr paid
  have all := Rent.allCalls funded
  split
  · next good =>
    have dust : Rent.leavesDust r amount ss = false := by
      unfold Residual at good
      simp [Rent.leavesDust];omega
    simp [Rent.finalize,guard,yes,funded,all,dust,settle]
  · next bad =>
    have dust : Rent.leavesDust r amount ss = true := by
      unfold Residual at bad
      simp [Rent.leavesDust];omega
    rw [Rent.rollback _ _ _ _ _ _ _ (.inr (.inr dust)),all]

end Program.BankSetupLedger
