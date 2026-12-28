import RegisterResidualEntry
import RegisterProof

namespace Program.RegisterSlices
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents EventBuffer

/-! Construct the three little-endian slice descriptors for placement.
The hash is a runtime service. Only its public input and returned word
are relevant to the choice of a shard. -/

def desc (src n : Ptr) := encode 8 src.toNat ++ encode 8 n.toNat
abbrev base (s : SvmState) := s.stackSp-80
def args (s : SvmState) (l p : Ptr) :=
  let buf := base s
  let t := {s with stackSp := buf}
  let t := pair t buf 0 (AccountView.keyPtr p) 32
  let t := pair t buf 16 (l+42) 4
  pair t buf 32 (l+8) 1

theorem push {s t : SvmState} {p : Ptr} {pre : Bytes} (h : Sized 80 s t p pre)
    (i a n : Ptr) (len : pre.length = i.toNat) (fit : i.toNat + 16 ≤ 80) :
    Sized 80 s (pair t p i a n) p (pre ++ desc a n) := by
  have off : p+i = p+UInt64.ofNat pre.length := by rw [len,UInt64.ofNat_toNat]
  have one := wide h _ a off (by omega)
  have next : p+(i+8) = p+UInt64.ofNat (pre ++ encode 8 a.toNat).length := by
    rw [List.length_append,width,len,UInt64.ofNat_add,UInt64.ofNat_toNat];rfl
  rw [desc,← List.append_assoc]
  exact wide one _ n next (by rw [List.length_append,width];omega)

theorem header {s : SvmState} {p a n : Ptr} {xs : Bytes}
    (h : Output.Span s p (desc a n ++ xs)) (room : p.toNat+16 ≤ 2^64) :
    s.readU64 p = a ∧ s.readU64 (p+8) = n ∧ Output.Span s (p+16) xs := by
  obtain ⟨d,tail⟩ := appendRead _ _ _ _ h
  unfold desc at d
  obtain ⟨first,second⟩ := appendRead _ _ _ _ d
  rw [width] at second
  rw [desc,List.length_append,width,width] at tail
  have left : BytesAt s p (encode 8 a.toNat) := ⟨by rw [width];omega,first⟩
  have right : BytesAt s (p+8) (encode 8 n.toNat) := by
    refine ⟨?_,second⟩
    have pos : (p+8).toNat = p.toNat+8 := u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
    rw [width,pos];omega
  exact ⟨(AccountImage.tagEq left (by simp [width]) a).mpr (List.take_of_length_le (by simp [width])),
    (AccountImage.tagEq right (by simp [width]) n).mpr (List.take_of_length_le (by simp [width])),tail⟩

structure Image (s : SvmState) (l p : Ptr) (k : Key) (mid : Bytes) : Prop where
  room : 80 < s.stackSp.toNat
  aligned : (base s).toNat % 8 = 0
  key : Address.Stored s (AccountView.keyPtr p) k
  id : BytesAt s (l+42) mid
  width : mid.length = 4
  version : s.mem (l+8) = 7
  aboveId : s.stackSp.toNat ≤ (l+42).toNat
  aboveV : s.stackSp.toNat ≤ (l+8).toNat

variable {s : SvmState} {l p : Ptr} {k : Key} {mid : Bytes}

theorem top (room : 80 < s.stackSp.toNat) : (base s).toNat + 80 = s.stackSp.toNat := by
  unfold base
  rw [u64_sub_toNat_noWrap (by change 80 ≤ _;omega),show (80:Ptr).toNat = 80 by rfl]
  omega

theorem built (h : Image s l p k mid) :
    Sized 80 s (args s l p) (base s) (desc (AccountView.keyPtr p) 32 ++ desc (l+42) 4 ++
      desc (l+8) 1) := by
  have init := startAt 80 s (base s) (Nat.le_of_eq (top h.room))
  have one := push init 0 (AccountView.keyPtr p) 32 rfl (by decide)
  have two := push one 16 (l+42) 4 (by simp [desc,width]) (by decide)
  exact push two 32 (l+8) 1 (by simp [desc,width]) (by decide)

def message (k : Key) (mid : Bytes) := asBytes k ++ mid ++ [7]

theorem gathered (h : Image s l p k mid) :
    (args s l p).hasNullSlice (base s) 3 = false ∧
    (args s l p).readSliceVec (base s) 3 = message k mid := by
  have room := h.room
  have hi := top room
  have limit := s.stackSp.toNat_lt
  have result := built h
  have all := result.bytes
  rw [List.append_assoc] at all
  obtain ⟨a,b,ds⟩ := header all (by omega)
  have step : (base s+16).toNat = (base s).toNat+16 :=
    u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  obtain ⟨c,d,rest⟩ := header ds (by omega)
  have next : (base s+16+16).toNat = (base s+16).toNat+16 :=
    u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have full : Output.Span (args s l p) (base s+16+16) (desc (l+8) 1 ++ []) := by
    rw [List.append_nil];exact rest
  obtain ⟨e,f,_⟩ := header full (by omega)
  have below : Below s (args s l p) (base s) := ⟨rfl,result.keeps⟩
  have addr := EventBuffer.read (keepInput h.key.bytes h.key.above below).data
  have id := EventBuffer.read (keepInput h.id h.aboveId below).data
  rw [width] at addr
  rw [h.width] at id
  have keyAbove := h.key.above
  have idAbove := h.aboveId
  have vAbove := h.aboveV
  have nz₁ : AccountView.keyPtr p ≠ 0 := by intro eq;have := congrArg UInt64.toNat eq;rw [UInt64.toNat_zero] at this;omega
  have nz₂ : l+42 ≠ 0 := by intro eq;have := congrArg UInt64.toNat eq;rw [UInt64.toNat_zero] at this;omega
  have nz₃ : l+8 ≠ 0 := by intro eq;have := congrArg UInt64.toNat eq;rw [UInt64.toNat_zero] at this;omega
  have ver : (args s l p).readBytes (l+8) 1 = [7] := by
    simp only [SvmState.readBytes,SvmState.readU8,result.keeps _ vAbove,h.version]
  simp only [SvmState.hasNullSlice,SvmState.readSliceVec,a,b,c,d,e,f]
  constructor
  · simp [nz₁,nz₂,nz₃]
  · change (args s l p).readBytes (AccountView.keyPtr p) 32 ++
      ((args s l p).readBytes (l+42) 4 ++ ((args s l p).readBytes (l+8) 1 ++ [])) = _
    rw [addr,id,ver,List.append_nil,message,List.append_assoc]
    rfl

end Program.RegisterSlices
