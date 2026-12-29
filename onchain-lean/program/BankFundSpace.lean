import BankSetupOrder
import BankFundingRefusal

namespace Program.BankFundSpace
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable BankSetupMap ObserveFundBank
variable {v w z : SvmState} {acc : Bool} {b : UInt8} {k q d m g pid : Ptr} {keys : Nat → Key}

/- The snapshot and accumulator can still be duplicate markers when
the first creation is attempted. Use only earlier validated slots to
bound the next read. -/
structure Slot (p : Ptr) (xs : List SerializedAccSpec) (i : Nat) : Prop where
  low : ACC_MEM_LO.toNat ≤ (accPtr p xs i).toNat
  owner : (AccountView.ownerPtr (accPtr p xs i)).toNat = (accPtr p xs i).toNat+40
  funds : (accPtr p xs i+ABI.accLamportsOffset).toNat = (accPtr p xs i).toNat+72
  data : (AccountView.dataPtr (accPtr p xs i)).toNat = (accPtr p xs i).toNat+88
  key : (AccountView.keyPtr (accPtr p xs i)).toNat = (accPtr p xs i).toNat+8
  pad : (accPtr p xs i).toNat+88+10240 ≤ (accPtr p xs (i+1)).toNat

variable (h : BankObserved.Input s p xs len)
include h

theorem slot (idx : i < xs.length) (orig : (descriptor xs i).isDup = false) : Slot p xs i := by
  have eq := (List.getElem?_eq_some_iff.mp (BankTable.member idx)).choose_spec
  obtain ⟨valid,lo,_,_,room⟩ := BankLayout.slot h.wire (BankTable.member idx) orig
  rw [ValidAccSlot,ite_eq_right (by simp [orig])] at valid
  have stride : 88 + 10240 ≤ (descriptor xs i).stride.toNat := by
    have bound := (accStride_bounds _ valid.2.2.2.2.2.2.2.2).1
    rw [show ABI.maxPermittedDataIncrease.toNat = 10240 by rfl] at bound
    rw [SerializedAccSpec.stride,ite_eq_right (by simp [orig])]
    omega
  have next := accOffsetNat_succ idx
  rw [eq] at next
  refine ⟨lo,u64_add_ofNat_toNat_noWrap (k := 40) (by omega),
    u64_add_ofNat_toNat_noWrap (k := 72) (by omega),u64_add_ofNat_toNat_noWrap (k := 88) (by omega),
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega),?_⟩
  rw [h.wire.accPtr_toNat (Nat.le_of_lt idx),h.wire.accPtr_toNat (k := i+1) idx]
  omega

theorem monotone (le : i ≤ j) (idx : j ≤ xs.length) :
    (accPtr p xs i).toNat ≤ (accPtr p xs j).toNat := by
  rw [h.wire.accPtr_toNat (Nat.le_trans le idx),h.wire.accPtr_toNat idx]
  exact Nat.add_le_add_left (accOffsetNat_mono le idx) _

theorem prior (le : i < j) (idx : j ≤ xs.length) (orig : (descriptor xs i).isDup = false) :
    (accPtr p xs i).toNat+88+10240 ≤ (accPtr p xs j).toNat :=
  Nat.le_trans (slot h (Nat.lt_of_lt_of_le le idx) orig).pad (monotone h (i := i+1) le idx)

theorem after (idx : i < xs.length) :
    (accPtr p xs (i+1)).toNat ≤ (OwnerPair.message p xs).toNat := by
  have low := monotone h (i := i+1) (j := xs.length) idx (Nat.le_refl _)
  have top := h.wire.noWrap
  have last : (afterAccsPtr p xs).toNat = p.toNat+8+totalAccsBytes xs :=
    h.wire.accPtr_toNat (Nat.le_refl _)
  have msg : (OwnerPair.message p xs).toNat = (afterAccsPtr p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  change _ ≤ (afterAccsPtr p xs).toNat at low
  omega

omit h in
theorem store (ok : ObserveFundRecord.save d m b acc s = .ok () t)
    (room : (AccountView.dataPtr d).toNat+42 ≤ 2^64)
    (sep : (AccountView.keyPtr m).toNat+32 ≤ (AccountView.dataPtr d).toNat) :
    t.stackSp = s.stackSp ∧ t.rent = s.rent ∧ traceOf t = traceOf s ∧
    ∀ k, ¬ inSpanNat (AccountView.dataPtr d) 42 k → t.mem k = s.mem k := by
  let ptr := AccountView.dataPtr d
  have out : (ptr+10).toNat = ptr.toNat+10 := u64_add_ofNat_toNat_noWrap (k := 10) (by unfold ptr;omega)
  have span : OwnerBytes.Span (ptr+10) (AccountView.keyPtr m) 32 := by
    unfold ptr at *
    have len32 : (32:Ptr).toNat = 32 := rfl
    exact ⟨by omega,by omega,.inr (by omega)⟩
  let hdr := CreateStore.header s ptr (ObserveFundRecord.disc acc) b
  have init : Create.init d (ObserveFundRecord.disc acc) b s = .ok () hdr := rfl
  have cp := OwnerBytes.copyStep hdr _ _ _ span
  change (Create.init d (ObserveFundRecord.disc acc) b >>= fun _ =>
      memcpy (ptr+10) (AccountView.keyPtr m) 32) s = _ at ok
  simp only [Bind.bind,SolanaM.bind,init,cp] at ok
  cases ok
  refine ⟨rfl,rfl,rfl,?_⟩
  intro a no
  have high : ptr.toNat+42 ≤ 2^64 := room
  change ¬ inSpanNat ptr 42 a at no
  unfold inSpanNat at no
  have x : (ptr+8).toNat = ptr.toNat+8 := u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have y : (ptr+9).toNat = ptr.toNat+9 := u64_add_ofNat_toNat_noWrap (k := 9) (by omega)
  rw [OwnerBytes.outside _ _ _ _ span _ (by unfold inSpanNat;change ¬ (_ ∧ a.toNat < _ + 32);omega)]
  unfold hdr CreateStore.header
  rw [MemBytes.writeU8_mem_outside _ _ _ _ (by intro e;subst a;omega),
      MemBytes.writeU8_mem_outside _ _ _ _ (by intro e;subst a;omega),UInt64.add_zero,
      MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]

end Program.BankFundSpace
