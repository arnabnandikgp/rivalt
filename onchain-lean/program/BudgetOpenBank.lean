import BudgetOpenRoute

namespace Program.BudgetOpenBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BankWire (message)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}

open BudgetOpenRule
variable {f : Fixed}

open BudgetOpenHeader (Slots slots)
open StartInput (Input)
variable {q : Slots}

variable {count : Ptr}

open BudgetOpenEffect (Service Ready)

/-- The runtime supplies only serialization and external services
for checks that are reached. No owner, signature or financial check
is assumed to succeed. The clock and invocation height are unused. -/
structure Bank (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (env : Governance.Env)
    (rt : Runtime) (rows : List Row) : Prop where
  input : Input s p len xs rt rows
  service : ∀ f tail, rows = Fixed.list f tail → selected (message s p xs len) →
    distinct f = true → header rt f → Service s (slots p len xs) env rt f

def Tried (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (rows : List Row) :=
  let q := slots p len xs
  5 ≤ xs.length ∧ selected (message s p xs len) ∧ BudgetOpenHeader.check q s = .ok () s ∧
    ∃ f tail, rows = Fixed.list f tail ∧
    BudgetOpenCall.Tried s q f

theorem prepared (b : Bank s p len xs env rt (f.list rest))
    (sel : selected (message s p xs len)) (diff : distinct f = true) (head : header rt f) :
    Ready s (slots p len xs) env rt (message s p xs len) f :=
  BudgetOpenEffect.prepared (b.service f rest rfl sel diff head)
    (BudgetOpenInput.images b.input ((BudgetOpenInput.unique b.input).mpr diff))
    head sel (Nat.le_trans (by decide) b.input.bank.room) diff
    (BudgetOpenRead.layout b.input diff)
    (BankLayout.instruction b.input.bank.wire b.input.bank.low).2.1

theorem reached (b : Bank s p len xs env rt rows) :
    Tried s p len xs rows ↔ called rt (message s p xs len) rows = true := by
  constructor
  · rintro ⟨_,sel,h,f,tail,rfl,tried⟩
    obtain ⟨diff,head,_⟩ := (BudgetOpenInput.checked b.input).mp h
    exact (BudgetOpenCall.reached (prepared b sel diff head).payment tail).mp tried
  · intro ok
    match rows with
    | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] =>
      simp [called] at ok
    | a::c::m::y::z::tail =>
      let f : Fixed := ⟨a,c,m,y,z⟩
      change (proposed rt (message s p xs len) f).isSome = true at ok
      obtain ⟨k,req⟩ := Option.isSome_iff_exists.mp ok
      obtain ⟨sel,diff,head,_⟩ := BudgetOpenPlan.proposedIff.mp req
      have h : Input s p len xs rt (f.list tail) := b.input
      exact ⟨BudgetOpenInput.many h,sel,(BudgetOpenInput.checked h).mpr ⟨diff,head,rfl⟩,
        f,tail,rfl,(BudgetOpenCall.reached
          (prepared (rest:=tail) b sel diff head).payment tail).mpr ok⟩

end Program.BudgetOpenBank
