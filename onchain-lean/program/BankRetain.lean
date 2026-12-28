import BankRegion

namespace Program.BankRetain
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTable BankFrame
variable {writes : Nat → Prop}
open BankRegion

structure Preserved (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (len : Ptr) (writes : Nat → Prop) : Prop where
  serialized : ValidSerializedInput t p xs len
  sameRecord : ∀ i, i < xs.length → ¬writes i →
    BankTable.record t p xs i = BankTable.record s p xs i
  instruction : message t p xs len = message s p xs len
  program : program t p xs len = program s p xs len
  outside : Only s t p xs writes

variable (tab : Table s p xs len) (only : Only s t p xs writes)
include tab only

theorem kept (hi : i < xs.length) (untouched : ¬writes i) :
    BankTable.record t p xs i = BankTable.record s p xs i := by
  have bound := ends tab hi hi (Nat.le_refl _)
  have := (accPtr p xs xs.length).toNat_lt
  have eq := BankPreserve.words (noData tab hi only untouched) (by omega)
  exact congrArg (fun bs => {BankTable.record s p xs i with data := bs}) eq

theorem headerAt (hi : i < xs.length) :
    ValidAccSlot t (accPtr p xs i) xs[i] := by
  have valid := tab.wire.slotsValid i hi
  have orig := tab.original _ hi
  simp [descriptor,hi] at orig
  have b := offset tab hi
  have := (data p xs i).toNat_lt
  exact header valid orig (noHeader tab hi only) (by omega)

theorem preserve : Preserved s t p xs len writes := by
  let z := afterAccsPtr p xs
  have hi := tab.wire.noWrap
  have lo := tab.wire.aboveAccLo
  have below := tab.below
  have pos : z.toNat = p.toNat+8+totalAccsBytes xs := tab.wire.accPtr_toNat (Nat.le_refl _)
  have msg : (OwnerPair.message p xs).toNat = z.toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by change z.toNat + 8 < _;omega)
  have pid : (OwnerPair.program p xs len).toNat = z.toNat+8+len.toNat := by
    rw [OwnerPair.program,u64_add_toNat_noWrap (by omega),msg]
  have start : same s t p 8 := by
    intro k low high
    apply only k (by omega)
    intro j hj _
    have := starts tab hj
    have := offset tab hj
    unfold inSpanNat
    omega
  have last (q : Ptr) (n : Nat) (after : z.toNat ≤ q.toNat) : same s t q n := by
    intro k low high
    apply only k (by omega)
    intro j hj _
    have endAt : (data p xs j).toNat+(descriptor xs j).dataLen.toNat ≤ z.toNat :=
      ends tab hj hj (Nat.le_refl _)
    unfold inSpanNat
    omega
  refine ⟨⟨lo,hi,tab.wire.lenLt64,?_,fun _ hk => headerAt tab only hk,?_⟩,
    fun _ hk => kept tab only hk,?_,?_,only⟩
  · exact (MemBytes.readU64_of_mem_eq (by omega) start).trans tab.wire.numAccsEq
  · exact (MemBytes.readU64_of_mem_eq (by change z.toNat+8 ≤ _;omega)
      (last z 8 (by omega))).trans tab.wire.ixLenEq
  · exact BankPreserve.words (last (OwnerPair.message p xs) len.toNat (by omega)) (by omega)
  · have eq := pubkey (last (OwnerPair.program p xs len) 32 (by omega)) (by omega) 0 (by decide)
    rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at eq
    exact congrArg identity eq

end Program.BankRetain
