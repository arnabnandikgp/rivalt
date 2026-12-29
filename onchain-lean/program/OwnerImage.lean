import OwnerEntry

/-! Read the same little-endian words in the LeanSVM memory and the
host's serialized account. Indexing is confined to the supplied bytes. -/
namespace Program.OwnerImage
open LeanSVM LeanSVM.Verify Venue Wire CashWire

structure BytesAt (s : SvmState) (p : Ptr) (xs : Bytes) : Prop where
  fits : p.toNat + xs.length ≤ 2^64
  data : ∀ i (hi : i < xs.length), s.mem (p+UInt64.ofNat i) = xs[i]

theorem encodedByte (width x i : Nat) (hi : i < (encode width x).length) :
    (encode width x)[i] = UInt8.ofNat (x >>> (8*i)) := by
  induction width generalizing i x with
  | zero => simp [encode] at hi
  | succ n ih =>
    cases i with
    | zero => simp [encode]
    | succ i =>
      simp only [encode,List.getElem_cons_succ]
      rw [ih,Nat.shiftRight_eq_div_pow,Nat.shiftRight_eq_div_pow,
        Nat.div_div_eq_div_mul,Nat.mul_succ, Nat.pow_add,Nat.mul_comm (2^(8*i))]

theorem equalBytes {s : SvmState} {p : Ptr} {xs : Bytes} (h : BytesAt s p xs)
    (off width x : Nat) (fit : off+width ≤ xs.length) (size : x < 256^width)
    (mem : ∀ j, j < width →
      s.mem (p+UInt64.ofNat off+UInt64.ofNat j) = UInt8.ofNat (x >>> (8*j))) :
    Wire.read xs off width = x := by
  have len : ((xs.drop off).take width).length = width := by
    simp only [List.length_take,List.length_drop]; omega
  have eq : (xs.drop off).take width = encode width x := by
    apply List.ext_getElem (by rw [len,Wire.width])
    intro j hj right
    have atByte := mem j (by omega)
    rw [UInt64.add_assoc,← UInt64.ofNat_add,h.data _ (by omega)] at atByte
    rw [List.getElem_take,List.getElem_drop,encodedByte,atByte]
  rw [Wire.read,eq,roundTrip _ _ size]

theorem read32 {s : SvmState} {p : Ptr} {xs : Bytes} (h : BytesAt s p xs)
    (off : Nat) (fit : off+4 ≤ xs.length) :
    (s.readU32 (p+UInt64.ofNat off)).toNat = Wire.read xs off 4 := by
  symm
  apply equalBytes h _ _ _ fit (UInt32.toNat_lt _)
  intro j hj
  rw [← MemBytes.readU32_mem_byte _ _ hj,← UInt8.toNat_inj,UInt32.toNat_toUInt8,
    UInt32.toNat_shiftRight,UInt32.toNat_ofNat',UInt8.toNat_ofNat',
    Nat.mod_eq_of_lt (by omega : 8*j < 2^32),Nat.mod_eq_of_lt (by omega : 8*j < 32)]

theorem read64 {s : SvmState} {p : Ptr} {xs : Bytes} (h : BytesAt s p xs)
    (off : Nat) (fit : off+8 ≤ xs.length) :
    (s.readU64 (p+UInt64.ofNat off)).toNat = Wire.read xs off 8 := by
  symm
  apply equalBytes h _ _ _ fit (UInt64.toNat_lt _)
  intro j hj
  rw [← MemBytes.readU64_mem_byte _ _ hj,← UInt8.toNat_inj,UInt64.toNat_toUInt8,
    UInt64.toNat_shiftRight,UInt64.toNat_ofNat',UInt8.toNat_ofNat',
    Nat.mod_eq_of_lt (by omega : 8*j < 2^64),Nat.mod_eq_of_lt (by omega : 8*j < 64)]

theorem readable (s : SvmState) (m market : Ptr) (raw listed : Raw)
    (margin : BytesAt s m raw.data) (terms : BytesAt s (AccountView.dataPtr market) listed.data)
    (size : raw.data.length = 1698) (len : listed.data.length = 83) :
    OwnerIndex.Readable s m market raw (UInt32.ofNat (Wire.read listed.data 42 4)) := by
  have count : (s.readU32 (m+150)).toNat = Wire.read raw.data 150 4 :=
    read32 margin 150 (by omega)
  have id : (s.readU32 (AccountView.dataPtr market+42)).toNat = Wire.read listed.data 42 4 :=
    read32 terms 42 (by omega)
  have seq : (s.readU64 (m+101)).toNat = Wire.read raw.data 101 8 :=
    read64 margin 101 (by omega)
  refine ⟨size ▸ margin.fits,size,?_,?_,?_,?_,?_⟩
  · rw [UInt32.toNat_toUInt64,count]
  · intro bound
    rw [UInt64.le_iff_toNat_le,UInt32.toNat_toUInt64,count,show (16:UInt64).toNat = 16 by rfl] at bound
    have off := read64 margin (154+96*Wire.read raw.data 150 4) (by omega)
    rw [UInt64.ofNat_add,UInt64.ofNat_mul,← count] at off
    rw [word,←count,←off,UInt64.ofNat_toNat]
    rw [UInt64.add_assoc,← UInt32.toNat_toUInt64,UInt64.ofNat_toNat]
    rfl
  · rw [word,←seq,UInt64.ofNat_toNat]
  · rw [←id,UInt32.ofNat_toNat]
  · intro i _ small
    have off := read32 margin (154 + 96*i) (by omega)
    rw [UInt64.ofNat_add,UInt64.ofNat_mul] at off
    rw [RiskWire.marketAt,←off,UInt32.ofNat_toNat,OwnerScan.loc,UInt64.add_assoc]
    rfl

theorem entry {s : SvmState} {input : Ptr} {specs : List SerializedAccSpec}
    (hv : ValidSerializedInput s input specs (OwnerEntry.wireLength s input specs))
    (sizeIx : 8 ≤ OwnerEntry.wireLength s input specs) (len : specs.length = 3)
    (ix : BytesAt s (afterAccsPtr input specs + 8) [116,223,191,72,63,82,23,90])
    (raw listed : Raw) (size : raw.data.length = 1698) (terms : listed.data.length = 83)
    (sorted : (Membership.slots raw).Pairwise Membership.before)
    (images : ∀ t u, OwnerEntry.Accounts s input specs t u →
      BytesAt u (OwnerEntry.parent input specs) raw.data ∧
      BytesAt u (AccountView.dataPtr (accPtr input specs 2)) listed.data) :
    GovernProof.Success (Owner.entry input s) ↔
      (∃ t u, OwnerEntry.Accounts s input specs t u) ∧
      ∃ out, Membership.update raw (UInt32.ofNat (Wire.read listed.data 42 4)) = some out := by
  have wire := read64 ix 0 (by decide)
  have tag : s.readU64 (afterAccsPtr input specs+8) = OwnerEntry.tag := by
    rw [← UInt64.toNat_inj]
    rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at wire
    exact wire.trans (by decide)
  apply OwnerEntry.route hv sizeIx len tag sorted
  intro t u valid
  obtain ⟨ma,a⟩ := images t u valid
  exact readable _ _ _ _ _ ma a size terms

end Program.OwnerImage
