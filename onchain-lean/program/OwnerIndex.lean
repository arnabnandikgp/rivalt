import OwnerFresh
import Venue.Placement

/-! Connect the host's ascending list insertion with the program's
descending moves. The relation starts at successful account preparation. -/
namespace Program.OwnerIndex
open LeanSVM Venue Venue.Membership CashWire RiskWire OwnerScan

structure Image (s : SvmState) (m n : Ptr) (raw : Raw) : Prop where
  fits : m.toNat + 1698 ≤ 2^64
  size : raw.data.length = 1698
  count : n.toNat = Wire.read raw.data 150 4
  room : n.toNat ≤ 15
  inactive : word raw (154 + 96 * Wire.read raw.data 150 4) = 0
  sequence : s.readU64 (m+101) = word raw 101
  id : ∀ i, i < n.toNat → s.readU32 (loc (m+154) i) = marketAt raw i

theorem capacity {s : SvmState} {m n : Ptr} {raw : Raw} (im : Image s m n raw) :
    Fits (m+154) := by
  have fit := im.fits
  unfold Fits
  rw [UInt64.toNat_add,show (154:UInt64).toNat = 154 by rfl]
  omega

theorem fromHeaders {s : SvmState} {m n : Ptr} {raw : Raw} {id : UInt32} {idx : Nat}
    (im : Image s m n raw) (gap : Placement.Gap (slots raw) id.toNat idx) :
    Split s (m+154) n id.toUInt64 idx := by
  rw [Placement.original,← im.count] at gap
  obtain ⟨le,left,right⟩ := gap
  refine ⟨capacity im,im.room,le,?_,?_⟩
  · intro j hj
    rw [im.id _ (by omega),UInt64.lt_iff_toNat_lt,UInt32.toNat_toUInt64,UInt32.toNat_toUInt64]
    exact left _ (by omega) hj
  · intro j hj h
    rw [im.id _ h,UInt64.lt_iff_toNat_lt,UInt32.toNat_toUInt64,UInt32.toNat_toUInt64]
    exact right _ h hj

theorem committed {s start : SvmState} {m n market pid : Ptr} {raw out : Raw} {id : UInt32}
    (ready : prepare m market pid start = .ok (m+154,n,id.toUInt64) s)
    (im : Image s m n raw) (sorted : (slots raw).Pairwise before)
    (updateOK : update raw id = some out) :
    ∃ post idx, Owner.attach m market pid start = .ok () post ∧
      OwnerFresh.Inserted s post m (m+154) n id.toUInt64 idx ∧
      Placement.Gap (slots raw) id.toNat idx ∧
      slots out = (slots raw).take idx ++ fresh id :: (slots raw).drop idx := by
  obtain ⟨idx,gap,result⟩ := Placement.readback im.size sorted updateOK
  have insertOK := OwnerFresh.insertion _ _ _ _ _ _ _ _ ready
    (OwnerFresh.layout m n im.fits im.room) (fromHeaders im gap)
  simp [update,Option.bind_eq_some_iff,Prod.exists] at updateOK
  obtain ⟨_,seq,h,_⟩ := updateOK
  have bumped := Transfer.next_iff.mpr (add_iff.mp h).2.2.2.1
  rw [im.sequence,bumped] at insertOK
  obtain ⟨post,ok,changed⟩ := insertOK
  exact ⟨post,idx,ok,changed,gap,result⟩

theorem refused {s start : SvmState} {m n market pid : Ptr} {raw : Raw} {id : UInt32}
    (ready : prepare m market pid start = .ok (m+154,n,id.toUInt64) s)
    (im : Image s m n raw) (sorted : (slots raw).Pairwise before)
    (failed : update raw id = none) :
    ∃ code scratch, Owner.attach m market pid start = .err code scratch ∧
      (code = 6007 ∨ code = 6010) := by
  by_cases dup : id.toNat ∈ (slots raw).map Prod.fst
  · simp only [slots,List.mem_map,List.mem_range] at dup
    obtain ⟨_,⟨i,hi,rfl⟩,same⟩ := dup
    have live := im.count.symm ▸ hi
    have target : s.readU32 (loc (m+154) i) = id := by
      rw [im.id i live,← UInt32.toNat_inj]
      exact same
    obtain ⟨u,err⟩ := rejectDuplicate _ _ _ _ _ _ _ _ ready (capacity im) im.room i live
      (by rw [target])
    exact ⟨6007,u,err,Or.inl rfl⟩
  obtain ⟨idx,gap,_⟩ := Placement.locate (fresh id) _ sorted dup
  have step := OwnerFresh.insertion _ _ _ _ _ _ _ _ ready
    (OwnerFresh.layout m n im.fits im.room) (fromHeaders im (id := id) gap)
  rw [im.sequence] at step
  cases bump : Transfer.next (word raw 101) with
  | none =>
    rw [bump] at step
    obtain ⟨u,err⟩ := step
    exact ⟨6010,u,err,Or.inr rfl⟩
  | some next =>
    have size : (slots raw).length < 16 := by
      simp only [slots,List.length_map,List.length_range,← im.count]
      exact Nat.lt_succ_of_le im.room
    have ok := (add_iff (xs := slots raw) (id := id)
      (session := word raw (154 + 96 * Wire.read raw.data 150 4)) (seq := word raw 101)
      (next := next) (ys := Venue.Membership.insert (fresh id) (slots raw))).mpr
      ⟨im.inactive,size,dup,Transfer.next_iff.mp bump,rfl⟩
    simp [update,ok] at failed

open Program.Owner

def context (m market pid : Ptr) : SolanaM Unit := do
  requireNonDup market
  requireKeyEq (AccountView.ownerPtr market) pid
  check ((← AccountView.dataLen market) == 83)
  let a := AccountView.dataPtr market
  check ((← loadU64 a 0) == 0x9ac6e30037d5bedb)
  let buf ← stackAlloc 88
  storeU64 buf 48 0x74656b72616d
  seed buf 0 (buf + 48) 6
  seed buf 16 (a + 42) 4
  seed buf 32 (a + 9) 1
  check ((← createProgramAddress buf 3 pid (buf + 56)) == 0)
  requireKeyEq (buf + 56) (AccountView.keyPtr market)
  SolanaM.require ((← loadU8 m 78) == 1 && (← loadU8 a 8) == 7 && (← loadU8 a 46) == 1) 6006
  requireKeyEq (a + 10) (m + 10) 6006

def readInputs (m a : Ptr) : SolanaM (Ptr × Ptr × Ptr) := do
  let n := (← loadU32 m 150).toUInt64
  check (n <= 16)
  let base := m + 154
  SolanaM.require ((← loadU64 base (96*n)) == 0) 6042
  SolanaM.require (n < 16) 6011
  let target := (← loadU32 a 42).toUInt64
  return (base,n,target)

theorem prepareEq (m market pid : Ptr) :
    prepare m market pid =
      (context m market pid >>= fun _ => readInputs m (AccountView.dataPtr market)) := by
  simp only [context,GovernRole.assoc]
  rfl

theorem inputs (s : SvmState) (m a : Ptr) :
    readInputs m a s =
      let n := s.readU32 (m+150)
      if n.toUInt64 ≤ 16 then
        if s.readU64 (m+154+96*n.toUInt64) = 0 then
          if n.toUInt64 < 16 then .ok (m+154,n.toUInt64,(s.readU32 (a+42)).toUInt64) s
          else .err 6011 s
        else .err 6042 s
      else .err Err.invalidAccountData s := by
  simp only [readInputs,Bind.bind,SolanaM.bind,loadU32,rawLoadU32,loadU64,rawLoadU64,
    Owner.check,SolanaM.require,decide_eq_true_eq,beq_iff_eq]
  by_cases size : (s.readU32 (m+150)).toUInt64 ≤ 16
  · simp only [size,ite_true,SolanaM.pure]
    by_cases free : s.readU64 (m+154+96*(s.readU32 (m+150)).toUInt64) = 0
    · simp only [free,ite_true,SolanaM.pure]
      by_cases capacity : (s.readU32 (m+150)).toUInt64 < 16 <;>
        simp only [capacity,ite_true,ite_false] <;> rfl
    · simp only [free,ite_false,SolanaM.fail]
  · simp only [size,ite_false,SolanaM.fail]

theorem checked (start s : SvmState) (m market pid : Ptr)
    (valid : context m market pid start = .ok () s) :
    let n := (s.readU32 (m+150)).toUInt64
    let target := (s.readU32 (AccountView.dataPtr market+42)).toUInt64
    Owner.attach m market pid start =
      if n ≤ 16 then
        if s.readU64 (m+154+96*n) = 0 then
          if n < 16 then
            (do let pos ← scan (m+154) n target 15 n
                finish m (m+154) n target pos : SolanaM Unit) s
          else .err 6011 s
        else .err 6042 s
      else .err Err.invalidAccountData s := by
  rw [attachEq,prepareEq]
  simp only [Bind.bind,SolanaM.bind,valid,inputs]
  by_cases size : (s.readU32 (m+150)).toUInt64 ≤ 16
  · simp only [size,ite_true]
    by_cases free : s.readU64 (m+154+96*(s.readU32 (m+150)).toUInt64) = 0
    · simp only [free,ite_true]
      by_cases room : (s.readU32 (m+150)).toUInt64 < 16 <;>
        simp only [room,ite_true,ite_false]
    · simp only [free,ite_false]
  · simp only [size,ite_false]

structure Readable (s : SvmState) (m market : Ptr) (raw : Raw) (id : UInt32) : Prop where
  fits : m.toNat + 1698 ≤ 2^64
  size : raw.data.length = 1698
  count : (s.readU32 (m+150)).toUInt64.toNat = Wire.read raw.data 150 4
  session : (s.readU32 (m+150)).toUInt64 ≤ 16 →
    s.readU64 (m+154+96*(s.readU32 (m+150)).toUInt64) =
    word raw (154 + 96 * Wire.read raw.data 150 4)
  sequence : s.readU64 (m+101) = word raw 101
  target : s.readU32 (AccountView.dataPtr market+42) = id
  headers : ∀ i, i < Wire.read raw.data 150 4 → i < 16 →
    s.readU32 (loc (m+154) i) = marketAt raw i

theorem agreement (s start : SvmState) (m market pid : Ptr) (raw : Raw) (id : UInt32)
    (valid : context m market pid start = .ok () s)
    (im : Readable s m market raw id) (sorted : (slots raw).Pairwise before) :
    GovernProof.Success (Owner.attach m market pid start) ↔ ∃ out, update raw id = some out := by
  let n := (s.readU32 (m+150)).toUInt64
  have count : n.toNat = Wire.read raw.data 150 4 := im.count
  have ok : (∃ out, update raw id = some out) →
      n < 16 ∧ word raw (154 + 96 * Wire.read raw.data 150 4) = 0 := by
    rintro ⟨out,yes⟩
    simp [update,Option.bind_eq_some_iff,Prod.exists] at yes
    obtain ⟨_,_,ok,_⟩ := yes
    obtain ⟨free,limit,_⟩ := add_iff.mp ok
    simp only [slots,List.length_map,List.length_range] at limit
    rw [UInt64.lt_iff_toNat_lt,count]
    exact ⟨limit,free⟩
  have test := checked start s m market pid valid
  change Owner.attach m market pid start = (if n ≤ 16 then _ else _) at test
  by_cases size : n ≤ 16
  · rw [ite_eq_left size,im.session size] at test
    by_cases free : word raw (154 + 96 * Wire.read raw.data 150 4) = 0
    · rw [ite_eq_left free] at test
      by_cases room : n < 16
      · have ready : prepare m market pid start = .ok (m+154,n,id.toUInt64) s := by
          rw [prepareEq]
          simp only [Bind.bind,SolanaM.bind,valid,inputs]
          unfold n at *
          rw [ite_eq_left size,im.session size,ite_eq_left free,ite_eq_left room,im.target]
        have limit : n.toNat ≤ 15 := Nat.le_of_lt_succ (UInt64.lt_iff_toNat_lt.mp room)
        have image : Image s m n raw := ⟨im.fits,im.size,count,limit,free,im.sequence,
          fun i hi => im.headers i (by omega) (by omega)⟩
        constructor
        · rintro ⟨post,success⟩
          cases answer : update raw id with
          | some out => exact ⟨out,rfl⟩
          | none =>
            obtain ⟨code,u,error,_⟩ := refused ready image sorted answer
            rw [error] at success
            contradiction
        · rintro ⟨out,yes⟩
          obtain ⟨post,_,commit,_⟩ := committed ready image sorted yes
          exact ⟨post,commit⟩
      · rw [ite_eq_right room] at test
        simp [GovernProof.Success,test]
        exact fun out yes => room (ok ⟨out,yes⟩).1
    · rw [ite_eq_right free] at test
      simp [GovernProof.Success,test]
      exact fun out yes => free (ok ⟨out,yes⟩).2
  · rw [ite_eq_right size] at test
    simp [GovernProof.Success,test]
    intro out yes
    have lt := (ok ⟨out,yes⟩).1
    rw [UInt64.le_iff_toNat_le] at size
    rw [UInt64.lt_iff_toNat_lt] at lt
    omega

end Program.OwnerIndex
