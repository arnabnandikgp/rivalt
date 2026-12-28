import GovernProof

namespace Program.GovernRole
open LeanSVM Venue Program.GovernProof Program.Owner Program.Govern

def context (domain acc pid : Ptr) : SolanaM Unit := do
  record acc pid 88 0x9afdf9e918c5db2e
  requireWritable acc
  let a := AccountView.dataPtr acc
  requireKeyEq (a+10) (AccountView.keyPtr domain)
  let buf ← stackAlloc 136
  storeU64 buf 96 0x656c6f72
  seed buf 0 (buf+96) 4
  seed buf 16 (AccountView.dataPtr domain + 10) 2
  seed buf 32 (a+74) 4
  seed buf 48 (a+78) 1
  seed buf 64 (a+42) 32
  seed buf 80 (a+9) 1
  checkAddress acc pid buf 6 (buf+104)

def change (a ix : Ptr) : SolanaM Unit := do
  let expiry ← loadU64 ix 8
  if expiry == 0 then
    storeU64 a 79 0
    storeU8 a 87 0
    return ()
  let time ← stackAlloc 40
  check ((← getClock time) == 0)
  let now ← loadU64 time 32
  SolanaM.require ((expiry ^^^ 0x8000000000000000) > (now ^^^ 0x8000000000000000)) 6001
  storeU64 a 79 expiry
  storeU8 a 87 1

theorem assoc {α β γ : Type} (x : SolanaM α) (f : α → SolanaM β) (g : β → SolanaM γ) :
    (x >>= f) >>= g = (x >>= fun i => f i >>= g) := by
  funext s
  simp only [Bind.bind,SolanaM.bind]
  cases x s <;> rfl

theorem splitRole (domain acc pid ix : Ptr) :
    Govern.role domain acc pid ix =
      (context domain acc pid >>= fun _ => change (AccountView.dataPtr acc) ix) := by
  simp only [context,assoc]
  rfl

theorem revoke (s : SvmState) (a ix : Ptr) (h : s.readU64 (ix+8) = 0) :
    change a ix s = .ok () ((s.writeU64 (a+79) 0).writeU8 (a+87) 0) := by
  simp only [change,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,h,beq_self_eq_true,ite_true]
  rfl

theorem renew (s t c : SvmState) (a ix time : Ptr) (h : s.readU64 (ix+8) ≠ 0)
    (alloc : stackAlloc 40 s = .ok time t) (clock : getClock time t = .ok 0 c) :
    change a ix s =
    let expiry := s.readU64 (ix+8)
    if (c.readU64 (time+32)).toBitVec.toInt < expiry.toBitVec.toInt then
      .ok () ((c.writeU64 (a+79) expiry).writeU8 (a+87) 1)
    else .err 6001 c := by
  simp only [change,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,
    show (s.readU64 (ix+8) == 0) = false by simp [h],Bool.false_eq_true,ite_false,alloc,clock,
    show Owner.check (0 == (0 : UInt64)) c = .ok () c by rfl,SolanaM.require,decide_eq_true_eq,
    OwnerDelegate.signedOrder]
  by_cases valid : (c.readU64 (time+32)).toBitVec.toInt < (s.readU64 (ix+8)).toBitVec.toInt
  · rw [ite_eq_left valid,ite_eq_left valid]; rfl
  · rw [ite_eq_right valid,ite_eq_right valid]; rfl

theorem badContext (s u : SvmState) (domain acc pid ix code : Ptr)
    (failed : context domain acc pid s = .err code u) :
    Govern.role domain acc pid ix s = .err code u := by
  rw [splitRole]
  simp only [Bind.bind,SolanaM.bind,failed]

theorem signedRole (start s : SvmState) (domain acc pid ix : Ptr) (xs : Wire.Bytes)
    (r : CashWire.Raw) (now : Int) (ctx : context domain acc pid start = .ok () s)
    (wire : (s.readU64 (ix+8)).toNat = Wire.read xs 8 8)
    (clock : s.readU64 (ix+8) ≠ 0 → ∃ time t c, stackAlloc 40 s = .ok time t ∧
      getClock time t = .ok 0 c ∧ (c.readU64 (time+32)).toBitVec.toInt = now) :
    Success (Govern.role domain acc pid ix start) ↔
      ∃ z, Governance.renew r (RiskWire.signed xs 8 8) now = some z := by
  rw [splitRole]
  simp only [Bind.bind,SolanaM.bind,ctx,Governance.renewal,← OwnerDelegate.signedRead wire]
  have zero : (s.readU64 (ix+8)).toBitVec.toInt = 0 ↔ s.readU64 (ix+8) = 0 := by
    rw [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec,← UInt64.toNat_inj,UInt64.toNat_zero]
    have := (s.readU64 (ix+8)).toNat_lt
    split <;> omega
  by_cases h : s.readU64 (ix+8) = 0
  · rw [revoke _ _ _ h]
    simp [Success,zero.mpr h]
  · obtain ⟨time,t,c,alloc,tick,timeEq⟩ := clock h
    rw [renew _ _ _ _ _ _ h alloc tick]
    simp only [Success,timeEq,zero,h,false_or]
    split <;> rename_i future <;> simp [future]

end Program.GovernRole
