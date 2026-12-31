import PlacementMarketQuote

namespace Program.PlacementMarketMove
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementInsert (ptr shift)
open OwnerBytes (Span afterCopy copyStep)
variable {s : SvmState} {ma : Ptr} {n i : Nat}

structure Room (ma : Ptr) : Prop where
  low : 17179869184 ≤ ma.toNat
  high : ma.toNat+154+96*16+8 < 2^64

def slot (ma : Ptr) (i : Nat) := ptr ma (UInt64.ofNat i)

theorem Room.pos (h : Room ma) (i : Nat) (hi : i ≤ 16) :
    (slot ma i).toNat = ma.toNat+154+96*i := by
  have := h.high
  have base : (ma+154).toNat = ma.toNat+154 :=
    u64_add_ofNat_toNat_noWrap (k:=154) (by omega)
  have s : ((96:Ptr)*UInt64.ofNat i).toNat = 96*i := by
    rw [UInt64.toNat_mul,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (show i < 2^64 by omega),
      show (96:Ptr).toNat = 96 by rfl,Nat.mod_eq_of_lt (by omega)]
  unfold slot ptr
  rw [u64_add_toNat_noWrap (by omega),base,s]

theorem Room.address (h : Room ma) (i : Nat) (hi : i < 16) (s : SvmState) :
    inputAddr (slot ma i) 96 s = .ok (slot ma i) s := by
  have := h.low
  have := h.high
  have := h.pos i (by omega)
  exact inputAddr_ok (by omega) (by change (slot ma i).toNat+96 < 2^64;omega) s

theorem Room.span (h : Room ma) (hi : n+1 < 16) :
    Span (slot ma (n+1)) (slot ma n) 96 := by
  have := h.high
  have := h.pos n (by omega)
  have := h.pos (n+1) (by omega)
  constructor <;> rw [show (96:Ptr).toNat = 96 by rfl] <;> omega

def copied (s : SvmState) (ma : Ptr) (n : Nat) :=
  afterCopy s (slot ma (n+1)) (slot ma n) 96

theorem memory (h : Room ma) (hi : n+1 < 16) (s : SvmState) (j : Ptr) :
    (copied s ma n).mem j =
      if ma.toNat+154+96*(n+1) ≤ j.toNat ∧ j.toNat < ma.toNat+154+96*(n+2)
      then s.mem (j-96) else s.mem j := by
  have src := h.pos n (by omega)
  have dst := h.pos (n+1) (by omega)
  split
  · rename_i yes
    let k := j.toNat-(slot ma (n+1)).toNat
    have small : k < 96 := by unfold k;omega
    have x : slot ma (n+1)+UInt64.ofNat k = j := by
      apply UInt64.toNat_inj.mp
      rw [u64_add_ofNat_toNat_noWrap (by unfold k;have := j.toNat_lt;omega)]
      unfold k;omega
    have y : slot ma n+UInt64.ofNat k = j-96 := by
      apply UInt64.toNat_inj.mp
      rw [u64_add_ofNat_toNat_noWrap (by unfold k;have := j.toNat_lt;omega),
        u64_sub_toNat_noWrap (by change 96 ≤ j.toNat;omega),show (96:Ptr).toNat = 96 by rfl]
      unfold k;omega
    have m := OwnerBytes.inside s (slot ma (n+1)) (slot ma n) 96 k small
    rw [x,y] at m
    exact m
  · exact OwnerBytes.outside _ _ _ _ (h.span hi) _ (by unfold inSpanNat;rw [show (96:Ptr).toNat = 96 by rfl];omega)

theorem earlier (h : Room ma) (hi : n+1 < 16) (s : SvmState) (le : i < n) :
    (copied s ma n).readU32 (slot ma i) = s.readU32 (slot ma i) := by
  have := h.pos i (by omega)
  have := h.high
  refine MemBytes.readU32_of_mem_eq (by omega) (fun j _ _ => ?_)
  rw [memory h hi,ite_eq_right (by omega)]

end Program.PlacementMarketMove
