import CollectQuote
import CollectPayment

namespace Program.CollectEffect
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Portfolio WideMemory OwnerEvents CollectCeiling CollectCharge CollectDebit CollectCost CollectLedger CollectPost CollectFunding CollectQuote CollectPayment

/-! A successful lookup leaves the ledger and pool disjoint from
the pricing scratch. The overflow check can be stated on the original
pool and the reference credit, before any of the writes. -/
def FitsCredit (s : SvmState) (p : Ptr) (d dust : Nat) (seq : Ptr) :=
  value s (p+48) + d < 2^128 ∧ value s (p+64) + dust < 2^128 ∧
  Transfer.next (s.readU64 (p+80)) = some seq

structure Pending (s u : SvmState) (ctx r l p : Ptr) (total paid d : Nat)
    (f : Custody.State) : Prop where
  base : principal u p r = value s (p+48) + d
  rounding : residual u p r = value s (p+64) + surplus total paid d
  counter : u.readU64 (p+80) = s.readU64 (p+80)
  account : Allocation u l f (paid+d)
  price : Paid u ctx (paid+d)
  debt : value u (r+48) = d
  dust : value u (r+64) = surplus total paid d
  keep : ∀ j : Ptr, (j.toNat < ctx.toNat+128 ∨ ctx.toNat+152 ≤ j.toNat) →
    (j.toNat < r.toNat+64 ∨ r.toNat+80 ≤ j.toNat) →
    (j.toNat < l.toNat+44 ∨ l.toNat+52 ≤ j.toNat) →
    (j.toNat < l.toNat+60 ∨ l.toNat+68 ≤ j.toNat) → u.mem j = s.mem j
  level : u.stackSp = s.stackSp
  quiet : traceOf u = traceOf s

variable {s t u v : SvmState} {ctx r l p seq : Ptr} {total paid d : Nat} {f : Custody.State}

theorem state (room : Layout ctx r l p)
    (costs : Priced s t ctx r total paid d) (moved : Shift t u l (delta paid d))
    (a : Allocation u l f (paid+d)) : Pending s u ctx r l p total paid d f := by
  obtain ⟨a1,a2,a3,a4⟩ := room
  have x : (ctx+128).toNat = ctx.toNat+128 := u64_add_ofNat_toNat_noWrap (k := 128) (by omega)
  have w : (ctx+144).toNat = ctx.toNat+144 := u64_add_ofNat_toNat_noWrap (k := 144) (by omega)
  have y : (r+48).toNat = r.toNat+48 := u64_add_ofNat_toNat_noWrap (k := 48) (by omega)
  have z : (r+64).toNat = r.toNat+64 := u64_add_ofNat_toNat_noWrap (k := 64) (by omega)
  have above (j : Ptr) (ge : p.toNat ≤ j.toNat) : u.mem j = s.mem j :=
    (moved.keep j (by omega) (by omega)).trans (costs.keep j (by omega) (by omega))
  have pool (i : Ptr) (le : i.toNat ≤ 64) : value u (p+i) = value s (p+i) := by
    have e : (p+i).toNat = p.toNat+i.toNat := u64_add_toNat_noWrap (by omega)
    exact WideMemory.unchanged (by unfold Fits;omega) (fun j ge _ => above j (by omega))
  have below (i : Ptr) (le : i.toNat+16 ≤ l.toNat) : value u i = value t i :=
    WideMemory.unchanged (by unfold Fits;omega) (fun j _ lt => moved.keep j (by omega) (by omega))
  have d1 := (below (r+48) (by omega)).trans costs.debt
  have d2 := (below (r+64) (by omega)).trans costs.dust
  have charge : u.readU64 (ctx+144) = t.readU64 (ctx+144) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j _ lt => moved.keep j (by omega) (by omega))
  have q : (p+80).toNat = p.toNat+80 := u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  exact ⟨by rw [principal,pool 48 (by decide),d1],by rw [residual,pool 64 (by decide),d2],
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => above j (by omega)),a,
    ⟨(below _ (by omega)).trans costs.next.ticks,by rw [charge,costs.next.charged]⟩,d1,d2,
    fun j r1 r2 r3 r4 => (moved.keep j r3 r4).trans (costs.keep j r1 r2),
    moved.level.trans costs.level,moved.quiet.trans costs.quiet⟩

theorem agrees (h : Pending s u ctx r l p total paid d f) :
    Allowed u p r seq ↔ FitsCredit s p d (surplus total paid d) seq := by
  rw [Allowed,FitsCredit,h.base,h.rounding,h.counter]

end Program.CollectEffect
