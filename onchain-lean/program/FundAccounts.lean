import FundLookup

namespace Program.FundAccounts
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck

structure View (s : SvmState) (m f x pid : Ptr) (e : Env) (terms cfg prev : Raw) : Prop where
  funding : Image s f cfg
  acc : Image s x prev
  id : Address.Stored s pid e.runtime.clearing
  market : Address.Stored s (AccountView.keyPtr m) terms.account.key
  size : cfg.data.length = 283
  length : prev.data.length = 150
  room : 88 ≤ s.stackSp.toNat
  lookups : FundLookup.Responses s m f x pid e terms cfg prev

def Allowed (e : Env) (terms cfg prev : Raw) :=
  Observation.funding e terms cfg = true ∧
  Governance.record e prev [Creation.seed "fund_acc",field terms 42 4] 150
    [251,204,54,250,248,132,212,22] = true ∧ key prev 10 = terms.account.key ∧
  prev.account.writable = true

def inspect (m f x pid : Ptr) : SolanaM Unit := do
  Govern.record f pid 283 0x70b07353a75d9d9c
  Govern.record x pid 150 0x16d484f8fa36ccfb
  requireWritable x
  requireKeyEq (AccountView.dataPtr f+10) (AccountView.keyPtr m)
  requireKeyEq (AccountView.dataPtr x+10) (AccountView.keyPtr m)
  Owner.check ((← loadU8 (AccountView.dataPtr f) 42) <= 1 &&
    (← loadU32 (AccountView.dataPtr f) 63) <= 32)

theorem parts (m f x pid : Ptr) :
    Fund.accounts m f x pid =
      (inspect m f x pid >>= fun _ => FundLookup.keys m f x pid) := by
  simp only [inspect,FundLookup.keys,FundLookup.accKey,GovernRole.assoc]
  rfl

variable {s : SvmState} {m f x pid : Ptr} {e : Env} {terms cfg prev : Raw}
    (h : View s m f x pid e terms cfg prev)

include h in
theorem inspected (t : SvmState) :
    inspect m f x pid s = .ok () t ↔
      (Header e cfg 283 0x70b07353a75d9d9c ∧ Header e prev 150 0x16d484f8fa36ccfb ∧
       prev.account.writable = true ∧ key cfg 10 = terms.account.key ∧
       key prev 10 = terms.account.key ∧ byte cfg 42 ≤ 1 ∧ Wire.read cfg.data 63 4 ≤ 32) ∧
      t = s := by
  have fh (u : SvmState) := GovernInput.record (e := e) (t := u) h.funding h.id 283
    0x70b07353a75d9d9c h.size (by rw [h.size];decide)
  have xh (u : SvmState) := GovernInput.record (e := e) (t := u) h.acc h.id 150
    0x16d484f8fa36ccfb h.length (by rw [h.length];decide)
  have w : (¬s.mem (x+ABI.accIsWritableOffset) = 0) ↔ prev.account.writable = true := h.acc.writable
  have a : readPubkey s (AccountView.dataPtr f+10) = readPubkey s (AccountView.keyPtr m) ↔
      key cfg 10 = terms.account.key := GovernInput.linked h.funding h.market 10 (by rw [h.size];decide)
  have b : readPubkey s (AccountView.dataPtr x+10) = readPubkey s (AccountView.keyPtr m) ↔
      key prev 10 = terms.account.key := GovernInput.linked h.acc h.market 10 (by rw [h.length];decide)
  have flag : s.mem (AccountView.dataPtr f+42) = byte cfg 42 :=
    AccountImage.asByte h.funding.bytes 42 (by rw [h.size];decide)
  have n : (s.readU32 (AccountView.dataPtr f+63)).toNat = Wire.read cfg.data 63 4 :=
    read32 h.funding.bytes 63 (by rw [h.size];decide)
  have cap : s.readU32 (AccountView.dataPtr f+63) ≤ 32 ↔ Wire.read cfg.data 63 4 ≤ 32 := by
    rw [UInt32.le_iff_toNat_le,n];rfl
  simp [inspect,Owner.check,bind_ok_iff,OwnerContext.one,fh,xh,requireWritable_ok_iff,
    requireKeyEq_ok_iff,w,a,b,require_ok_iff,cap,flag,and_assoc]

include h in
theorem checked : Spec s (Fund.accounts m f x pid s) 88 (Allowed e terms cfg prev) := by
  rw [parts]
  apply GovernCheck.change (before (inspected h) (FundLookup.checked h.funding h.acc h.room h.lookups))
  simp only [Header,Allowed,Observation.funding,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,
    GovernContract.record_iff,GovernContract.Record,and_assoc]
  constructor
  · rintro ⟨p,q,r,v,w,i,j,k,l,z,wr,a,b,c,n,one,two⟩
    exact ⟨p,q,r,v,w,one,a,c,n,i,j,k,l,z,two,b,wr⟩
  · rintro ⟨p,q,r,v,w,one,a,c,n,i,j,k,l,z,two,b,wr⟩
    exact ⟨p,q,r,v,w,i,j,k,l,z,wr,a,b,c,n,one,two⟩

theorem count (ok : Allowed e terms cfg prev) : Wire.read cfg.data 63 4 ≤ 32 := by
  have yes := ok.1
  simp only [Observation.funding,Bool.and_eq_true,decide_eq_true_eq] at yes
  exact yes.2

end Program.FundAccounts
