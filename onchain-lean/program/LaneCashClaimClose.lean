import ReleaseLogClose
import LaneCashClaimBuffer

namespace Program.LaneCashClaimClose
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance (asBytes field)
open EventBuffer FundBuffer
open LaneEndEventWord (putWord putByte)
open LaneCashWire (Accounts)
open LaneCashPlan (Plan)
variable {s t u : SvmState} {ctx p r m b key prior rev : Ptr}
    {ma pos record : Raw} {xs ys : Bytes} {cap : Nat} {a : Accounts} {plan : Plan}

variable {v n : Ptr}

theorem close (pre : Prefix 296 s t p (descriptor p v ++ xs) n.toNat)
    (size : n.toNat ≤ 280) :
    ∃ u, ReleaseLogClose.finish p n t = .ok () u ∧ GovernEmit.Emits s u xs ∧ u.stackSp = t.stackSp := by
  have room := pre.frame.room
  have top := s.stackSp.toNat_lt
  have pos : (p+8).toNat = p.toNat+8 := u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have hd := (appendRead _ _ _ _ pre.frame.bytes).1
  have first : BytesAt t p (encode 8 (p+16).toNat) :=
    ⟨by rw [width];omega,(appendRead _ _ _ _ hd).1⟩
  have read := read64 first 0 (by rw [width];decide)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,Wire.read,List.drop_zero,
    List.take_of_length_le (by rw [width];decide),roundTrip _ _ (p+16).toNat_lt] at read
  let w := t.writeU64 (p+8) n
  have ptr : w.readU64 p = p+16 := by
    unfold w
    rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]
    exact UInt64.toNat_inj.mp read
  have len : (descriptor p v).length = 16 := by simp [descriptor,width]
  have done := LaneCashClaimBuffer.replace (u := w) pre len (fun j ge =>
    MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)) rfl ptr n
    (SvmState.readU64_writeU64_same ..) size
  have total := pre.length
  rw [List.length_append,len] at total
  have op := finishAt n (by decide) done.frame (by omega)
  exact ⟨_,(bind_ok_iff ..).mpr ⟨(),w,rfl,op⟩,
    ⟨OwnerEmit.loggedTrace _ done.frame.trace,done.frame.keeps⟩,rfl⟩

def suffix (rev : Ptr) : Bytes :=
  if rev = 0 then [0] else [1] ++ encode 8 rev.toNat

def finish (b rev : Ptr) : SolanaM Unit := do
  if rev == 0 then
    storeU8 (b+16) 269 0
    ReleaseLogClose.finish b 270
  else
    storeU8 (b+16) 269 1
    storeU64 (b+16) 270 rev
    ReleaseLogClose.finish b 278

theorem run (pre : Prefix 296 s t b (descriptor b v ++ xs) 269) (rev : Ptr) :
    ∃ u, finish b rev t = .ok () u ∧ GovernEmit.Emits s u (xs ++ suffix rev) ∧
      u.stackSp = t.stackSp := by
  by_cases h : rev = 0
  · obtain ⟨w,x,y⟩ := putByte pre 0
    rw [List.append_assoc] at y
    obtain ⟨u,endOp,emit,lev⟩ := close (n := 270) y (by decide)
    simp only [finish,suffix,beq_iff_eq,h,ite_true]
    refine ⟨u,(bind_ok_iff ..).mpr ⟨(),w,x,endOp⟩,emit,?_⟩
    cases x
    exact lev
  · obtain ⟨w,x,y⟩ := putByte pre 1
    obtain ⟨q,op,z⟩ := putWord y rev
    simp only [List.append_assoc] at z
    obtain ⟨u,endOp,emit,lev⟩ := close (n := 278) z (by decide)
    simp only [finish,suffix,beq_iff_eq,h,ite_false]
    refine ⟨u,(bind_ok_iff ..).mpr ⟨(),w,x,(bind_ok_iff ..).mpr ⟨(),q,op,endOp⟩⟩,emit,?_⟩
    cases op
    cases x
    exact lev

end Program.LaneCashClaimClose
