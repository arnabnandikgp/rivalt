import BankGrant

namespace Program.BankFrame
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
variable {s t : SvmState} {p q len : Ptr} {a d : SerializedAccSpec} {xs : List SerializedAccSpec}
    {i j : Nat} {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

/-! A margin write preserves all serialized metadata and instruction
bytes. The proof uses only the byte interval of the authorized write. -/
open BankWire

def same (s t : SvmState) (q : Ptr) (n : Nat) :=
  ∀ j : Ptr, q.toNat ≤ j.toNat → j.toNat < q.toNat+n → t.mem j = s.mem j

theorem word (h : same s t q i) (fit : q.toNat+i ≤ 2^64) (k : Nat) (le : k+8 ≤ i) :
    t.readU64 (q+UInt64.ofNat k) = s.readU64 (q+UInt64.ofNat k) := by
  have off : (q+UInt64.ofNat k).toNat = q.toNat+k := u64_add_ofNat_toNat_noWrap (by omega)
  exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => h j (by omega) (by omega))

theorem pubkey (h : same s t q i) (fit : q.toNat+i ≤ 2^64) (k : Nat) (le : k+32 ≤ i) :
    readPubkey t (q+UInt64.ofNat k) = readPubkey s (q+UInt64.ofNat k) := by
  have part (v : Nat) (endAt : v ≤ 24) :
      t.readU64 (q+UInt64.ofNat k+UInt64.ofNat v) = s.readU64 (q+UInt64.ofNat k+UInt64.ofNat v) := by
    rw [UInt64.add_assoc,← UInt64.ofNat_add]
    exact word h fit _ (by omega)
  simp only [readPubkey,Pubkey.mk.injEq]
  exact ⟨word h fit k (by omega),part 8 (by decide),part 16 (by decide),part 24 (by decide)⟩

theorem header (valid : ValidAccSlot s q a) (original : a.isDup = false)
    (eq : same s t q 88) (fit : q.toNat+88 ≤ 2^64) : ValidAccSlot t q a := by
  have bit (k : Nat) (small : k < 88) :
      t.readU8 (q+UInt64.ofNat k) = s.readU8 (q+UInt64.ofNat k) := by
    have off : (q+UInt64.ofNat k).toNat = q.toNat+k := u64_add_ofNat_toNat_noWrap (by omega)
    exact eq _ (by omega) (by omega)
  rw [ValidAccSlot,ite_eq_right (by simp [original])] at valid ⊢
  obtain ⟨a0,a1,a2,a3,a4,a5,a6,a7,a8⟩ := valid
  exact ⟨Eq.trans (eq q (by omega) (by omega)) a0,
    (bit 1 (by decide)).trans a1,(bit 2 (by decide)).trans a2,(bit 3 (by decide)).trans a3,
    (pubkey eq fit 8 (by decide)).trans a4,(pubkey eq fit 40 (by decide)).trans a5,
    (word eq fit 72 (by decide)).trans a6,(word eq fit 80 (by decide)).trans a7,a8⟩

end Program.BankFrame
