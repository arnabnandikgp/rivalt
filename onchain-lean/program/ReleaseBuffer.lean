import TickReceipt
import ReleaseBalance
import CollectLogLevel

namespace Program.ReleaseBuffer
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents EventBuffer FundBuffer

/-! The membership event writes its descriptor after the payload.
Track the original scratch bytes until both words are overwritten. -/
abbrev tag : Ptr := 0x69ba7d4503072022

def beginEvent : SolanaM Ptr := do
  let p ← stackAlloc 256
  storeU64 (p+16) 0 tag
  storeU8 (p+16) 8 7
  return p

def startBytes := encode 8 tag.toNat ++ [7]

variable {s t u : SvmState} {p : Ptr} {head xs : Bytes} {n : Nat}

theorem start (space : 256 ≤ s.stackSp.toNat) :
    let p := s.stackSp-256
    ∃ t head, beginEvent s = .ok p t ∧ head.length = 16 ∧
      Prefix 256 s t p (head ++ startBytes) 9 := by
  let p := s.stackSp-256
  let z := {s with stackSp := p}
  let head := List.ofFn (fun i : Fin 16 => s.mem (p+UInt64.ofNat i.val))
  have len : head.length = 16 := by simp [head]
  have room : p.toNat+256 = s.stackSp.toNat := by
    rw [show p = s.stackSp-256 by rfl,u64_sub_toNat_noWrap (by exact space)]
    change s.stackSp.toNat-256+256 = _
    omega
  have alloc : stackAlloc 256 s = .ok p z := (stackAlloc_ok_iff ..).mpr ⟨rfl,rfl⟩
  have pre : Sized 256 s z p head :=
    ⟨Nat.le_of_eq room,by intro i hi;simp only [head,z,List.getElem_ofFn],fun _ _ => rfl,rfl⟩
  have a := wide pre (p+16) tag (by rw [len];rfl) (by rw [len];decide)
  have b := single a (p+16+8) 7 (by simp [len,width,UInt64.add_assoc]) (by rw [List.length_append,len,width];decide)
  rw [List.append_assoc] at b
  refine ⟨_,head,?_,len,b,by simp [startBytes,len,width]⟩
  simp only [beginEvent,Bind.bind,SolanaM.bind,alloc,storeU64,rawStoreU64,
    storeU8,rawStoreU8,UInt64.add_zero]
  rfl

theorem replace (pre : Prefix 256 s t p (head ++ xs) n) (len : head.length = 16)
    (keep : ∀ j : Ptr, p.toNat+16 ≤ j.toNat → u.mem j = t.mem j)
    (trace : traceOf u = traceOf t) (first : u.readU64 p = p+16) (v : Ptr)
    (last : u.readU64 (p+8) = v) (size : n ≤ 240) :
    Prefix 256 s u p (descriptor p v ++ xs) n := by
  have room := pre.frame.room
  have endAt := s.stackSp.toNat_lt
  have count := pre.length
  rw [List.length_append,len] at count
  have addr : (p+16).toNat = p.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have hd := (appendRead _ _ _ _ pre.frame.bytes).2
  rw [len] at hd
  have after : BytesAt u (p+16) xs := FundEvent.move
    (show BytesAt t (p+16) xs from ⟨by omega,hd⟩) (fun j ge _ => keep j (by omega))
  have h : Output.Span u p (descriptor p v) := Output.join (n := 8) (width ..)
    (Output.word64 (congrArg UInt64.toNat first)) (Output.word64 (congrArg UInt64.toNat last))
  exact ⟨⟨room,Output.join (n := 16) (by simp [descriptor,width]) h after.data,
    fun j ge => (keep j (by omega)).trans (pre.frame.keeps j ge),trace.trans pre.frame.trace⟩,
    by simp [descriptor,width];omega⟩

theorem address (pre : Prefix 256 s t p (head ++ xs) 87) (len : head.length = 16) :
    ∃ u v, storeU64 p 0 (p+16) t = .ok () u ∧ Prefix 256 s u p (descriptor p v ++ xs) 87 := by
  have room := pre.frame.room
  have endAt := s.stackSp.toNat_lt
  let u := t.writeU64 p (p+16)
  have w : storeU64 p 0 (p+16) t = .ok () u := by rw [storeU64,rawStoreU64,UInt64.add_zero]
  refine ⟨u,u.readU64 (p+8),w,?_⟩
  apply replace (u := u) pre len _ rfl (SvmState.readU64_writeU64_same t p (p+16)) (u.readU64 (p+8)) rfl (by decide)
  intro j ge
  exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)

end Program.ReleaseBuffer
