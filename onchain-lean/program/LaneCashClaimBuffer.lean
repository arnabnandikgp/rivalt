import LaneCashFraction

namespace Program.LaneCashClaimBuffer
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance (asBytes field)
open EventBuffer FundBuffer
open LaneEndEventWord (putWord putByte)
open LaneCashWire (Accounts)
open LaneCashPlan (Plan)
variable {s t u : SvmState} {ctx p r m b key prior rev : Ptr}
    {ma pos record : Raw} {xs ys : Bytes} {cap n : Nat} {a : Accounts} {plan : Plan}

abbrev tag : Ptr := 0xc3e3eed42e60b717

def beginEvent : SolanaM Ptr := do
  let b ← stackAlloc 296
  storeU64 b 0 (b+16)
  storeU64 (b+16) 0 tag
  storeU8 (b+16) 8 7
  return b

variable {head : Bytes}

theorem replace (pre : Prefix 296 s t p (head ++ xs) n) (len : head.length = 16)
    (keep : ∀ j : Ptr, p.toNat+16 ≤ j.toNat → u.mem j = t.mem j)
    (trace : traceOf u = traceOf t) (first : u.readU64 p = p+16) (v : Ptr)
    (last : u.readU64 (p+8) = v) (size : n ≤ 280) :
    Prefix 296 s u p (descriptor p v ++ xs) n := by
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

theorem start (space : 296 ≤ s.stackSp.toNat) :
    let b := s.stackSp-296
    ∃ t v, beginEvent s = .ok b t ∧ Prefix 296 s t b (headerBytes b v tag) 9 := by
  let b := s.stackSp-296
  let z := {s with stackSp := b}
  let w := z.writeU64 b (b+16)
  let v := w.readU64 (b+8)
  have room : b.toNat+296 = s.stackSp.toNat := by
    rw [show b = s.stackSp-296 by rfl,u64_sub_toNat_noWrap (by exact space)]
    change s.stackSp.toNat-296+296 = _
    omega
  have hi := s.stackSp.toNat_lt
  have prep : Sized 296 s w b (descriptor b v) := by
    refine ⟨Nat.le_of_eq room,?_,?_,rfl⟩
    · exact Output.join (n:=8) (width ..)
        (Output.word64 (congrArg UInt64.toNat (SvmState.readU64_writeU64_same z b (b+16))))
        (Output.word64 rfl)
    · intro j ge
      exact MemBytes.writeU64_mem_outside z b j (b+16) (by omega) (by omega)
  have len : (descriptor b v).length = 16 := by simp [descriptor,width]
  have a := wide prep (b+16) tag (by rw [len];rfl) (by rw [len];decide)
  have c := single a (b+16+8) 7 (by simp [len,width,UInt64.add_assoc])
    (by rw [List.length_append,len,width];decide)
  refine ⟨_,v,?_,c,by simp [headerBytes,descriptor,width]⟩
  have alloc : stackAlloc 296 s = .ok b z := rfl
  simp only [beginEvent,Bind.bind,SolanaM.bind,alloc,storeU64,rawStoreU64,
    storeU8,rawStoreU8,UInt64.add_zero]
  rfl

end Program.LaneCashClaimBuffer
