import PackedObligation

namespace Program.PackedWalk
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Active)
open OrderRights (reserved)
open PackedRule (claim valid)
variable {mask count held amount : Ptr} {ip page : Raw} {ids : List Nat} {j : Nat}

/-- The executable right-shifts its copy of the mask once per row.
The reference always tests the original bit at the absolute index. -/
def Bits (page : Raw) (mask : Ptr) (j : Nat) :=
  ∀ n, mask.toNat.testBit n = (Active page).testBit (j+n)

theorem step (h : Bits page mask j) : Bits page (mask >>> 1) (j+1) := by
  intro n
  rw [UInt64.toNat_shiftRight,show (1:Ptr).toNat % 64 = 1 by rfl,
    Nat.shiftRight_eq_div_pow,show 2^1 = 2 by rfl,← Nat.testBit_succ,h,show j+n.succ = j+1+n by omega]

theorem off (h : Bits page mask j) :
    (mask &&& 1) = 0 ↔ ¬(Active page).testBit j = true := by
  have bit := h 0
  rw [Nat.add_zero,Nat.testBit_zero] at bit
  rw [← bit,decide_eq_true_eq,← UInt64.toNat_inj,UInt64.toNat_and,
    show (1:Ptr).toNat = 1 by rfl,UInt64.toNat_zero,Nat.and_one_is_mod]
  omega

theorem fits : amount ≤ 0xffffffffffffffff - held ↔ held.toNat+amount.toNat < 2^64 := by
  have hi : (0xffffffffffffffff:Ptr).toNat = 2^64-1 := by decide
  rw [UInt64.le_iff_toNat_le,u64_sub_toNat_noWrap (by rw [hi];have := held.toNat_lt;omega),hi]
  have := held.toNat_lt;omega

def selectedRows (page : Raw) (j width : Nat) :=
  (List.range' j width).filter (Active page).testBit

def Expected (page ip : Raw) (ids : List Nat) (count held : Ptr) :=
  (∀ i ∈ ids, valid page i) ∧
    count.toNat + ids.length = read ip.data 145 4 ∧
    held.toNat + reserved (ids.map (claim page)) = (word ip 137).toNat

theorem progress (one : valid page j) (eq : amount.toNat = (claim page j).held)
    (cap : count.toNat < 16) (room : amount ≤ 0xffffffffffffffff-held) :
    Expected page ip (j::ids) count held ↔ Expected page ip ids (count+1) (held+amount) := by
  have enough := fits.mp room
  have inc : (count+1).toNat = count.toNat+1 :=
    u64_add_toNat_noWrap (by change count.toNat+1 < 2^64;omega)
  simp only [Expected,List.forall_mem_cons,List.length_cons,List.map_cons,
    reserved,List.sum_cons,inc,u64_add_toNat_noWrap enough,eq,Nat.add_assoc,Nat.add_comm 1]
  rw [and_iff_right one]

theorem needed (ok : Expected page ip (j::ids) count held) :
    valid page j ∧ held.toNat + (claim page j).held < 2^64 := by
  have cash := ok.2.2
  simp only [reserved,List.map_cons,List.sum_cons] at cash
  have := (word ip 137).toNat_lt
  exact ⟨ok.1 j (by simp),by omega⟩

end Program.PackedWalk
