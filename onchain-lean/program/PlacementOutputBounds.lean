import PlacementLocal
import PlacementCostWire

namespace Program.PlacementOutputBounds
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PlaceWritten (Sources)
variable {s t : SvmState} {p ix : Ptr} {msg : Bytes} {packed : Bool}

abbrev before (p id : Ptr) (packed : Bool) : SolanaM Unit :=
  if packed then PlaceRow.mark p (id &&& 15) true else pure ()

abbrev location (p id : Ptr) (packed : Bool) : Ptr :=
  if packed then PlacementDestination.row p id else p

abbrev clear (p : Ptr) (packed : Bool) : SolanaM Unit :=
  if packed then memset p 0 390 else pure ()

theorem cleared (packed : Bool) (above : 0x400000000 ≤ p.toNat)
    (afterRow : p.toNat+390 ≤ ix.toNat) (image : BytesAt s ix msg) :
    ∃ t, clear p packed s = .ok () t ∧ BytesAt t ix msg := by
  cases packed
  · exact ⟨s,rfl,image⟩
  · have nz : p ≠ 0 := by rw [ne_eq,← UInt64.toNat_inj,UInt64.toNat_zero];omega
    obtain ⟨t,ok,h⟩ := PlaceClear.clear p s nz (by have := ix.toNat_lt;omega)
    exact ⟨t,ok,h.keep image (.inl afterRow)⟩

theorem reads (im : BytesAt s ix msg) (size : 152 ≤ msg.length) :
    loadU32 ix 140 s = .ok (UInt32.ofNat (PlaceShape.rows msg)) s ∧
    loadU64 ix 68 s = .ok (PlaceTerms.word msg 68) s ∧
    loadU64 ix 84 s = .ok (PlaceTerms.word msg 84) s := by
  have n : (s.readU32 (ix+140)).toNat = PlaceShape.rows msg := read32 im 140 (by omega)
  have q : s.readU64 (ix+68) = PlaceTerms.word msg 68 := PlaceTerms.atWord im 68 (by omega)
  have f : s.readU64 (ix+84) = PlaceTerms.word msg 84 := PlaceTerms.atWord im 84 (by omega)
  rw [← n,UInt32.ofNat_toNat,← q,← f]
  exact ⟨rfl,rfl,rfl⟩

theorem positions (above : 0x400000000 ≤ p.toNat) (afterRow : p.toNat+390 ≤ ix.toNat)
    (ok : PlaceTerms.Policy msg) (s : SvmState) :
    let count := (UInt32.ofNat (PlaceShape.rows msg)).toUInt64
    let tail := p+201+count*44
    inputAddr p 390 s = .ok p s ∧ SolanaM.require (count <= 3) 6025 s = .ok () s ∧
    inputAddr tail 57 s = .ok tail s := by
  have bound := PlaceLayout.count ok
  have := ix.toNat_lt
  let n := (UInt32.ofNat (PlaceShape.rows msg)).toUInt64
  have small : n.toNat ≤ 3 := by
    rw [show n = (UInt32.ofNat (PlaceShape.rows msg)).toUInt64 by rfl,UInt32.toNat_toUInt64,
      UInt32.toNat_ofNat',Nat.mod_eq_of_lt (by omega)];exact bound.2
  have add : (p+201).toNat = p.toNat+201 :=
    u64_add_ofNat_toNat_noWrap (k := 201) (by omega)
  have pos : (p+201+n*44).toNat = p.toNat+201+n.toNat*44 := by
    rw [UInt64.toNat_add,add,
      UInt64.toNat_mul,show (44:Ptr).toNat = 44 by rfl,Nat.mod_eq_of_lt (by omega : n.toNat*44 < 2^64),
      Nat.mod_eq_of_lt (by omega)]
  refine ⟨inputAddr_ok above (by change p.toNat+390 < _;omega) s,?_,inputAddr_ok ?_ ?_ s⟩
  · rw [require_ok_iff]
    exact ⟨decide_eq_true (UInt64.le_iff_toNat_le.mpr small),rfl⟩
  · change 0x400000000 ≤ (p+201+n*44).toNat;omega
  · change (p+201+n*44).toNat+57 < _;omega

end Program.PlacementOutputBounds
