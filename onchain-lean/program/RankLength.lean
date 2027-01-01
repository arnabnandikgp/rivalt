import RankHeader
import RankVectors

namespace Program.RankLength
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PackedBytes (atOffset)
variable {s t : SvmState} {p n : Ptr} {msg : Bytes}
open RankHeader (offset decode)
open CollectSequence (refused)
variable {len : Ptr}

def generations (msg : Bytes) := Wire.read msg 8 4
def start (msg : Bytes) := 16 + generations msg * 8
def entries (msg : Bytes) := Wire.read msg (generations msg * 8 + 12) 4
def Fits (msg : Bytes) := start msg + entries msg * 24 ≤ msg.length

theorem prefixWidth (g : UInt32) : (offset g.toUInt64).toNat = 16+g.toNat*8 := by
  have hi := g.toNat_lt
  have mul : (g.toUInt64*8).toNat = g.toNat*8 := by
    rw [UInt64.toNat_mul,UInt32.toNat_toUInt64]
    change g.toNat*8%2^64 = _
    exact Nat.mod_eq_of_lt (by omega)
  rw [offset,u64_add_toNat_noWrap (by rw [mul];change 16+_ < _;omega),mul]
  rfl

theorem total (g m : UInt32) :
    (offset g.toUInt64 + m.toUInt64*24).toNat = 16+g.toNat*8+m.toNat*24 := by
  have hi := g.toNat_lt
  have max := m.toNat_lt
  have mul : (m.toUInt64*24).toNat = m.toNat*24 := by
    rw [UInt64.toNat_mul,UInt32.toNat_toUInt64]
    change m.toNat*24%2^64 = _
    exact Nat.mod_eq_of_lt (by omega)
  rw [u64_add_toNat_noWrap (by rw [prefixWidth,mul];omega),prefixWidth,mul]

theorem table (im : BytesAt s p msg) (size : len.toNat = msg.length) :
    RankHeader.decode p len s = .ok n t ↔ Fits msg ∧ n.toNat = entries msg ∧ t = s := by
  by_cases hi : 16 ≤ msg.length
  · have first : 16 ≤ len := UInt64.le_iff_toNat_le.mpr (by rw [size];exact hi)
    have init : SolanaM.require (16 <= len) Err.invalidInstructionData s = .ok () s := by
      simp [SolanaM.require,first,SolanaM.pure]
    let g := s.readU32 (p+8)
    have count : g.toNat = generations msg := read32 im 8 (by omega)
    have fits : offset g.toUInt64 ≤ len ↔ start msg ≤ msg.length := by
      rw [UInt64.le_iff_toNat_le,prefixWidth,count,size,start]
    rw [RankHeader.decode,bind init,bind (RouteRule.intLoad ..)]
    by_cases width : start msg ≤ msg.length
    · have enough : SolanaM.require (offset g.toUInt64 <= len) Err.invalidInstructionData s =
          .ok () s := by simp [SolanaM.require,fits,width,SolanaM.pure]
      have location : p+g.toUInt64*8+12 = atOffset p (generations msg * 8 + 12) := by
        rw [← count,atOffset,UInt64.ofNat_add,UInt64.ofNat_mul,← UInt32.toNat_toUInt64,
          UInt64.ofNat_toNat,UInt64.add_assoc];rfl
      have read : (s.readU32 (p+g.toUInt64*8+12)).toNat = entries msg := by
        rw [location]
        exact read32 im _ (by unfold start at width;omega)
      unfold g at enough count read
      rw [bind enough,bind (RouteRule.intLoad ..)]
      simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,decide_eq_true_eq,
        UInt64.le_iff_toNat_le,total,read,count,size,pure_ok_iff,
        ← UInt64.toNat_inj,UInt32.toNat_toUInt64,Fits,start]
      constructor
      · rintro ⟨_,⟨valid,rfl⟩,eq,rfl⟩;exact ⟨valid,eq,rfl⟩
      · rintro ⟨valid,eq,rfl⟩;exact ⟨_,⟨valid,rfl⟩,eq,rfl⟩
    · have bad : SolanaM.require (offset g.toUInt64 <= len) Err.invalidInstructionData s =
          .err Err.invalidInstructionData s := by simp [SolanaM.require,fits,width,SolanaM.fail]
      have no : ¬Fits msg := by unfold Fits;omega
      unfold g at bad
      rw [refused bad]
      simp [no]
  · have small : ¬ (16:Ptr) ≤ len := by rw [UInt64.le_iff_toNat_le,size];exact hi
    have bad : SolanaM.require (16 <= len) Err.invalidInstructionData s =
        .err Err.invalidInstructionData s := by simp [SolanaM.require,small,SolanaM.fail]
    have no : ¬Fits msg := by unfold Fits start;omega
    rw [RankHeader.decode,refused bad]
    simp [no]

end Program.RankLength
