import OrderInput

namespace Program.OrderSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Env Row Selected Ready)
open OrderWrites (Written)
open OrderRoute (body call)
open OrderInput (Input setup)
open BankWire (message)
open GovernProof (Success)
variable {s u : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {a b : Row}
    {e : Env} {rows : List Row}

theorem distinct {rest : List Row} (q : Input s p len xs e (a::b::rest))
    (op : call p len xs e.height s = .ok () u) : a.raw.account.key ≠ b.raw.account.key := by
  have sz := q.count
  simp only [List.length_cons] at sz
  rw [call,body,bind_ok_iff] at op
  obtain ⟨_,_,first,_⟩ := op
  exact (OrderInput.second q).mp (BankDescriptor.original q.bank (by omega)
    (BankObserved.initial s) (OrderHeader.marker first).1)

variable (q : Input s p len xs e rows)
include q

theorem committed (op : OrderClose.run p e.height s = .ok () u) :
    ∃ a b, rows = [a,b] ∧ Selected (message s p xs len) ∧ Ready e a b ∧
      Written s u (accPtr p xs 0) (accPtr p xs 1) (a.funds+b.funds) := by
  have many : 2 ≤ xs.length := by
    apply Classical.byContradiction
    intro few
    rw [OrderRoute.small q.bank.wire (Nat.lt_of_not_ge few)] at op
    contradiction
  rw [OrderRoute.dispatch q.bank.wire q.bank.low many] at op
  split at op
  · rename_i sel
    have size := q.count
    match rows with
    | [] | [_] => simp at size;omega
    | a::b::rest =>
      have ne := distinct q op
      have pair := setup q ne
      obtain ⟨two,ready⟩ := (OrderPair.agreed pair ne).mp ⟨_,op⟩
      have n := congrArg UInt64.toNat two
      rw [MakerRoute.countEq q.bank.wire,show (2:Ptr).toNat = 2 by rfl] at n
      have drained : rest = [] := by
        apply List.eq_nil_of_length_eq_zero
        simp only [List.length_cons] at size;omega
      exact ⟨a,b,by rw [drained],sel,ready,OrderPair.writes pair op⟩
  · split at op <;> contradiction

theorem complete :
    Success (OrderClose.run p e.height s) ↔
      ∃ out, OrderRule.close e (message s p xs len) rows = some out := by
  constructor
  · rintro ⟨post,op⟩
    obtain ⟨a,b,eq,sel,ready,_⟩ := committed q op
    exact ⟨_,(OrderRule.commit ..).mpr ⟨a,b,eq,sel,ready,rfl⟩⟩
  · rintro ⟨out,ok⟩
    obtain ⟨a,b,rfl,sel,ready,_⟩ := (OrderRule.commit ..).mp ok
    have sz : xs.length = 2 := q.count.symm
    rw [OrderRoute.dispatch q.bank.wire q.bank.low (by omega),ite_eq_left sel]
    exact (OrderPair.agreed (setup q ready.1) ready.1).mpr ⟨by rw [sz];rfl,ready⟩

theorem quiet :
    observed (OrderClose.run p e.height s) = traceOf s := by
  by_cases enough : 2 ≤ xs.length
  · rw [OrderRoute.dispatch q.bank.wire q.bank.low enough]
    split
    · exact OrderRoute.silent ..
    · split <;> rfl
  · rw [OrderRoute.small q.bank.wire (Nat.lt_of_not_ge enough)]
    rfl

theorem refused :
    OrderRule.close e (message s p xs len) rows = none ↔
      ∃ code st, OrderClose.run p e.height s = .err code st ∧ traceOf st = traceOf s ∧
        OwnerReceipt.visible s (OrderClose.run p e.height s) = s := by
  have iff := complete q
  have trace := quiet q
  cases op : OrderClose.run p e.height s with
  | ok x post =>
    cases x
    obtain ⟨_,ok⟩ := iff.mp ⟨_,op⟩
    simp [ok]
  | err c post =>
    rw [op] at trace iff
    have none : OrderRule.close e (message s p xs len) rows = none := by
      cases eq : OrderRule.close e (message s p xs len) rows with
      | none => rfl
      | some out =>
        obtain ⟨u,absurd⟩ := iff.mpr ⟨_,eq⟩
        contradiction
    exact ⟨fun _ => ⟨c,post,rfl,trace,rfl⟩,fun _ => none⟩

end Program.OrderSigned
