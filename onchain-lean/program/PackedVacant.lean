import PackedRent

namespace Program.PackedVacant
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row Active)
open PackedRule (reconciled claims indices explains)
open PackedPlan (number cost result created)
open OwnerPair (program)
open OrderRights (Claim reserved)
variable {x count : Ptr} {a b c d sys other : Row} {msg : Bytes} {k : Key} {rt : StartRule.Runtime}
    {tail : List Row} {n : UInt8}

def page (rt : StartRule.Runtime) (a b c d : Row) (msg : Bytes) (k : UInt8) : Raw :=
  {d.raw with account := {d.raw.account with program := rt.env.program}, data := created a b c msg k}

def previous (tail : List Row) := tail.flatMap fun x => claims x.raw

theorem mask : Active (page rt a b c d msg n) = 0 := by
  change read (created a b c msg n) 107 2 = 0
  rw [Wire.read,PackedStored.vacant]
  rfl

theorem vacant : claims (page rt a b c d msg n) = [] := by
  simp [claims,indices,mask,Nat.zero_testBit]

theorem previousBook (ok : reconciled rt b.raw c.raw n tail = true) :
    explains c.raw (previous tail) ∧ ((previous tail).map Claim.id).Nodup := by
  match tail with
  | [] =>
    rw [PackedRule.reconciled,decide_eq_true_eq] at ok
    exact ⟨ok,List.nodup_nil⟩
  | [other] =>
    simp only [previous,List.flatMap_cons,List.flatMap_nil,List.append_nil]
    exact ⟨(PackedObligation.sibling.mp ok).2.2,PackedObligation.unique ok⟩
  | _::_::_ => simp [reconciled] at ok

/-- A new page has a zero activity mask. Adding it to either side of
the previous book preserves every identifier and amount, in order. -/
structure Book (ip dst : Raw) (tail : List Row) : Prop where
  inactive : Active dst = 0
  left : claims dst ++ previous tail = previous tail
  right : previous tail ++ claims dst = previous tail
  unique : ((previous tail).map Claim.id).Nodup
  count : (previous tail).length = read ip.data 145 4
  total : reserved (previous tail) = (word ip 137).toNat

theorem preserved (ok : reconciled rt b.raw c.raw (number msg) tail = true) :
    Book c.raw (page rt a b c d msg n) tail := by
  obtain ⟨⟨size,held⟩,ids⟩ := previousBook ok
  exact ⟨mask,by rw [vacant,List.nil_append],by rw [vacant,List.append_nil],ids,size,held⟩

theorem projected :
    (result rt msg a b c d sys tail n)[3]? =
      some ⟨page rt a b c d msg n,UInt64.ofNat (cost rt)⟩ ∧
    (result rt msg a b c d sys tail n).drop 4 = sys::tail := ⟨rfl,rfl⟩

end Program.PackedVacant
