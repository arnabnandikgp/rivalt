import BankRegions

namespace Program.BankStable
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire OwnerAdmission OwnerEntry
variable {s t : SvmState} {p len : Ptr} {a b d : SerializedAccSpec}
    {r : Runtime} {xs : List SerializedAccSpec} {i : Nat}

open BankTriple BankRegions BankPreserve BankFrame

structure Preserved (s t : SvmState) (p : Ptr) (a b d : SerializedAccSpec) (len : Ptr) : Prop where
  serialized : ValidSerializedInput t p [a,b,d] len
  owner : BankTriple.owner t p a b d = BankTriple.owner s p a b d
  instruction : message t p [a,b,d] len = message s p [a,b,d] len
  program : program t p [a,b,d] len = program s p [a,b,d] len

theorem stable (h : Input s p a b d len r) (keep : Unchanged s t p a b d) :
    Preserved s t p a b d len := by
  let x := signer p [a,b,d]
  let y := acc p [a,b,d]
  let z := OwnerThree.other p [a,b,d]
  let endAt := afterAccsPtr p [a,b,d]
  have addr : x.toNat = p.toNat+8 := by
    rw [show x = accPtr p [a,b,d] 0 by rfl,h.wire.accPtr_toNat (Nat.zero_le _)]
    rfl
  have off := (BankSpan.bounds h.wire (i := 0) rfl h.one).data
  change (AccountView.dataPtr x).toNat = x.toNat+88 at off
  have one : x.toNat+88+a.dataLen.toNat ≤ y.toNat :=
    (BankLayout.slot h.wire (i := 0) rfl h.one).2.2.1
  have two : y.toNat+88 = (parent p [a,b,d]).toNat := (headerEnd h).1
  have mid : (parent p [a,b,d]).toNat + 1698 ≤ z.toNat := (firstBound h).limit
  have three : z.toNat+88 = (OwnerThree.second p [a,b,d]).toNat := (headerEnd h).2
  have high : endAt.toNat+8+len.toNat+32 < 2^64 := by
    rw [show endAt = accPtr p [a,b,d] [a,b,d].length by rfl,h.wire.accPtr_toNat (Nat.le_refl _)]
    exact h.wire.noWrap
  have toEnd : (OwnerThree.second p [a,b,d]).toNat+d.dataLen.toNat ≤ endAt.toNat := (lastBound h).limit
  have msg : (OwnerPair.message p [a,b,d]).toNat = endAt.toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by change endAt.toNat+8 < _;omega)
  have pid : (OwnerPair.program p [a,b,d] len).toNat = endAt.toNat+8+len.toNat := by
    rw [OwnerPair.program,u64_add_toNat_noWrap (by omega),msg]
  refine ⟨⟨h.wire.aboveAccLo,h.wire.noWrap,h.wire.lenLt64,?_,?_,?_⟩,?_,?_,?_⟩
  · exact (MemBytes.readU64_of_mem_eq (by omega) (keep.front p 8 (by omega) (by omega))).trans h.wire.numAccsEq
  · intro k hk
    change k < 3 at hk
    match k with
    | 0 => exact BankFrame.header (h.wire.slotsValid 0 hk) h.one (keep.front x 88 (by omega) (by omega)) (by change x.toNat+88 ≤ _;omega)
    | 1 => exact BankFrame.header (h.wire.slotsValid 1 hk) h.two (keep.front y 88 (by omega) (by omega)) (by change y.toNat+88 ≤ _;omega)
    | 2 => exact BankFrame.header (h.wire.slotsValid 2 hk) h.three keep.middle (by change z.toNat+88 ≤ _;omega)
    | k+3 => omega
  · exact (MemBytes.readU64_of_mem_eq (by change endAt.toNat+8 ≤ _;omega)
      (keep.tail endAt 8 (by exact Nat.le_refl _))).trans h.wire.ixLenEq
  · have eq := words (keep.front (AccountView.dataPtr x) a.dataLen.toNat (by omega) (by omega)) (by omega)
    exact congrArg (fun data => {owner s p a b d with data}) eq
  · exact words (keep.tail _ len.toNat (by rw [msg];exact Nat.le_add_right _ _)) (by omega)
  · have eq := pubkey (keep.tail (OwnerPair.program p [a,b,d] len) 32
      (by rw [pid];change endAt.toNat ≤ _;omega)) (by omega) 0 (by decide)
    rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at eq
    exact congrArg identity eq

end Program.BankStable
