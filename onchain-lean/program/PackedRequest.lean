import PackedBank

namespace Program.PackedRequest
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedRule (reconciled)
open PackedPlan (number cost proposed permitted result attempt commit)
variable {a b c d sys : Row} {msg : Bytes} {rt : StartRule.Runtime} {rows tail : List Row}
    {n : UInt8} {out : List Row} {h : Ptr}

theorem requested :
    attempt rt msg (a::b::c::d::sys::tail) = some rows ↔
    ∃ n, proposed rt msg a b c d sys = some n ∧ permitted rt msg a b c ∧
      reconciled rt b.raw c.raw (number msg) tail = true ∧
      result rt msg a b c d sys tail n = rows := by
  simp only [attempt,Bind.bind,Option.bind_eq_some_iff]
  apply exists_congr
  intro n
  simp [guard,← and_assoc]

theorem shape (ok : attempt rt msg rows = some out) :
    ∃ a b c d sys tail n, rows = a::b::c::d::sys::tail ∧ proposed rt msg a b c d sys = some n ∧
      permitted rt msg a b c ∧ reconciled rt b.raw c.raw (number msg) tail = true ∧
      result rt msg a b c d sys tail n = out := by
  match rows with
  | a::b::c::d::sys::tail =>
    obtain ⟨n,req,ok,book,eq⟩ := requested.mp ok
    exact ⟨a,b,c,d,sys,tail,n,rfl,req,ok,book,eq⟩
  | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] => simp [attempt] at ok

theorem paid (pay : cost rt ≤ a.funds.toNat) :
    (UInt64.ofNat (a.funds.toNat-cost rt)).toNat + (UInt64.ofNat (cost rt)).toNat =
    a.funds.toNat := by
  have := UInt64.toNat_lt a.funds
  rw [UInt64.toNat_ofNat',UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega),
    Nat.mod_eq_of_lt (by omega)]
  omega

theorem returned (provisional : attempt rt msg (a::b::c::d::sys::tail) = some rows) :
    commit rt msg (a::b::c::d::sys::tail) =
      if a.funds.toNat = cost rt ∨ cost rt + 128*rt.rate ≤ a.funds.toNat then
        some rows else none := by
  obtain ⟨n,_,permit,_,rfl⟩ := requested.mp provisional
  have low := permit.1
  have := UInt64.toNat_lt a.funds
  have rem : (UInt64.ofNat (a.funds.toNat-cost rt)).toNat = a.funds.toNat-cost rt := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have ok : UInt64.ofNat (a.funds.toNat-cost rt) = 0 ∨
      128*rt.rate ≤ (UInt64.ofNat (a.funds.toNat-cost rt)).toNat ↔
      a.funds.toNat = cost rt ∨ cost rt+128*rt.rate ≤ a.funds.toNat := by
    rw [← UInt64.toNat_inj,rem,UInt64.toNat_zero]
    omega
  rw [commit,provisional]
  change (if UInt64.ofNat (a.funds.toNat-cost rt) = 0 ∨
      128*rt.rate ≤ (UInt64.ofNat (a.funds.toNat-cost rt)).toNat then
        some (result rt msg a b c d sys tail n) else none) = _
  split
  · rename_i h
    rw [ite_eq_left (ok.mp h)]
  · rename_i h
    rw [ite_eq_right (mt ok.mpr h)]

end Program.PackedRequest
