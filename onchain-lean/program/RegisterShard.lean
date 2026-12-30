import RegisterSlices

namespace Program.RegisterShard
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents RegisterSlices

/-! Match the placement service on the exact serialized input. Prove
the output word, mask and scratch frame for all eligible layouts. -/

def value (k : Key) (mid : Bytes) :=
  UInt16.ofNat (Wire.read (Sha256.hash (message k mid)) 0 2)

theorem readBack {s : SvmState} {p : Ptr} {xs : Bytes}
    (data : s.readBytes p xs.length = xs) (room : p.toNat+xs.length ≤ 2^64) :
    BytesAt s p xs := by
  refine ⟨room,?_⟩
  clear room
  induction xs generalizing p with
  | nil => intro i hi;simp at hi
  | cons b bs ih =>
    rw [List.length_cons,SvmState.readBytes,List.cons.injEq] at data
    intro i hi
    cases i with
    | zero => exact (show s.mem (p+UInt64.ofNat 0) = b by rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero];exact data.1)
    | succ i =>
      have next := ih data.2 i (by simp at hi;omega)
      rw [UInt64.add_assoc,show (1:UInt64) = UInt64.ofNat 1 by rfl,
        ← UInt64.ofNat_add,Nat.add_comm 1 i] at next
      exact next

def afterHash (s : SvmState) (l p : Ptr) (k : Key) (mid : Bytes) :=
  (args s l p).writeBytes (base s+48) (Sha256.hash (message k mid))

variable {s : SvmState} {l p : Ptr} {k : Key} {mid : Bytes}

theorem response (h : Image s l p k mid) :
    sha256 (base s) 3 (base s+48) (args s l p) = .ok 0 (afterHash s l p k mid) ∧
    (afterHash s l p k mid).readU16 (base s+48) = value k mid ∧
    GovernInput.Frame s (afterHash s l p k mid) 80 := by
  obtain ⟨nonnull,input⟩ := gathered h
  have hi := top h.room
  have room := h.room
  have limit := s.stackSp.toNat_lt
  have off : (base s+48).toNat = (base s).toNat+48 :=
    u64_add_ofNat_toNat_noWrap (k := 48) (by omega)
  have nonzero : base s ≠ 0 := by intro eq;rw [eq,UInt64.toNat_zero] at hi;omega
  have out : base s+48 ≠ 0 := by intro eq;rw [eq,UInt64.toNat_zero] at off;omega
  have req : ((base s+48 == 0 || ((3:UInt64) != 0 &&
      (base s == 0 || (base s).toNat % 8 != 0)) || (3:UInt64) > 20000 ||
      (args s l p).hasNullSlice (base s) (3:UInt64).toNat) = false) := by
    change (_ || (args s l p).hasNullSlice (base s) 3) = false
    simp [nonnull,nonzero,out,h.aligned]
  have n := Sha256.hash_length (message k mid)
  have fits : (base s+48).toNat + (Sha256.hash (message k mid)).length ≤ 2^64 := by omega
  have data := readBack (SvmState.readBytes_writeBytes_same (args s l p) _ _ fits) fits
  have word := OwnerRead.read16 data 0 (by omega)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at word
  refine ⟨?_,?_,?_,?_,?_⟩
  · unfold sha256 sysSha256
    rw [show (3:UInt64).toNat = 3 by rfl] at req ⊢
    simp only [req,Bool.false_eq_true,ite_false,input]
    rfl
  · unfold value
    rw [← word,UInt16.ofNat_toNat]
    rfl
  · unfold afterHash
    rw [stackKept]
    exact hi
  · intro x above
    unfold afterHash
    rw [SvmState.writeBytes_mem_outside _ _ _ _ fits (by omega)]
    exact (built h).keeps x above
  · exact (OwnerEvents.bytes ..).trans (built h).trace

def valid (n : Nat) := [1,2,4,8,16,32].contains n
def selected (k : Key) (mid : Bytes) (n : UInt16) := value k mid &&& (n-1)

theorem step (h : Image s l p k mid) :
    let n := s.readU16 (l+54)
    Register.shard l p s = if valid n.toNat then
      .ok (selected k mid n) (afterHash s l p k mid) else .err 6021 s := by
  obtain ⟨call,word,_⟩ := response h
  have start : stackAlloc 80 s = .ok (base s) {s with stackSp := base s} := rfl
  let action (n : UInt16) :=
    (do
      let buf ← stackAlloc 80
      Owner.seed buf 0 (AccountView.keyPtr p) 32
      Owner.seed buf 16 (l+42) 4
      Owner.seed buf 32 (l+8) 1
      Owner.check ((← sha256 buf 3 (buf+48)) == 0)
      return (← loadU16 buf 48) &&& (n-1) : SolanaM UInt16)
  have ok (n : UInt16) : action n s = .ok (selected k mid n) (afterHash s l p k mid) := by
    have eq : action n s = (sha256 (base s) 3 (base s+48) >>= fun rc => do
        Owner.check (rc == 0)
        return (← loadU16 (base s) 48) &&& (n-1)) (args s l p) := by
      simp only [action,Bind.bind,SolanaM.bind,start,Owner.seed,storeU64,rawStoreU64,args,pair]
    rw [eq]
    simp only [Bind.bind,SolanaM.bind,call,beq_self_eq_true,Owner.check,SolanaM.require,
      ite_true,SolanaM.pure,loadU16,rawLoadU16,word]
    rfl
  let n := s.readU16 (l+54)
  have eq : Register.shard l p s =
      (SolanaM.require (0 < n && n <= 32 && (n &&& (n-1)) == 0) 6021 >>= fun _ => action n) s := rfl
  rw [eq]
  simp only [Bind.bind,SolanaM.bind,SolanaM.require,RegisterProof.shardCapacity]
  unfold valid
  by_cases good : [1,2,4,8,16,32].contains n.toNat = true
  · rw [ite_eq_left good,ite_eq_left good]
    exact ok n
  · rw [ite_eq_right good,ite_eq_right good];rfl

end Program.RegisterShard
