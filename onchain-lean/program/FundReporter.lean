import FundAccounts
import GovernAccess

namespace Program.FundReporter
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck

def inspect (r d b pid : Ptr) : SolanaM Unit := do
  requireNonDup r
  requireSigner r
  Govern.record b pid 88 0x9afdf9e918c5db2e 6001
  requireKeyEq (AccountView.dataPtr b+10) (AccountView.keyPtr d)
  requireKeyEq (AccountView.dataPtr b+42) (AccountView.keyPtr r) 6001

def permission (a m clk : Ptr) : SolanaM Unit := do
  let expiry ← loadU64 a 79
  SolanaM.require ((← loadU32 a 74) == (← loadU32 m 42) &&
    (← loadU8 a 78) == 1 && (← loadU8 a 87) == 1 &&
    expiry < 0x8000000000000000 && (← loadU64 clk 32) < expiry) 6001

theorem parts (r d m b pid clk : Ptr) :
    Fund.reporter r d m b pid clk = (do
      inspect r d b pid
      GovernLookup.roleKey d b pid
      permission (AccountView.dataPtr b) (AccountView.dataPtr m) clk : SolanaM Unit) := by
  simp only [inspect,GovernLookup.roleKey,permission,GovernRole.assoc]
  rfl

theorem fields {s : SvmState} {p q : Ptr} {a m : Raw}
    (snap : BytesAt s p a.data) (market : BytesAt s q m.data)
    (asize : a.data.length = 88) (ms : m.data.length = 83) :
    s.readU32 (p+74) = s.readU32 (q+42) ↔ field a 74 4 = field m 42 4 := by
  have r : (s.readU32 (p+74)).toNat = Wire.read a.data 74 4 := read32 snap 74 (by omega)
  have j : (s.readU32 (q+42)).toNat = Wire.read m.data 42 4 := read32 market 42 (by omega)
  rw [← UInt32.toNat_inj,r,j]
  change decode (field a 74 4) = decode (field m 42 4) ↔ _
  have x := (Output.recover (field a 74 4)).2
  have y := (Output.recover (field m 42 4)).2
  rw [show (field a 74 4).length = 4 by simp [field,asize]] at x
  rw [show (field m 42 4).length = 4 by simp [field,ms]] at y
  exact ⟨fun h => x.symm.trans ((congrArg (encode 4) h).trans y),congrArg decode⟩


structure View (s : SvmState) (r d m b pid clk : Ptr) (e : Env) (rep dom terms authority : Raw) : Prop where
  signer : s.mem r = ABI.nonDupMarker
  signed : s.readU8 (r+ABI.accIsSignerOffset) ≠ 0 ↔ rep.signer = true
  reporter : Address.Stored s (AccountView.keyPtr r) rep.account.key
  domain : Address.Stored s (AccountView.keyPtr d) dom.account.key
  market : Image s m terms
  info : Image s b authority
  id : Address.Stored s pid e.runtime.clearing
  size : authority.data.length = 88
  ms : terms.data.length = 83
  room : 136 ≤ s.stackSp.toNat
  lookup : Derives e authority (GovernAccess.seeds dom authority) (GovernLookup.roleResult s d b pid)
  clock : ObserveTime.Values s clk e.clock
  high : s.stackSp.toNat ≤ clk.toNat
  fit : clk.toNat+40 ≤ 2^64
  positive : 0 ≤ e.clock.time

variable {s : SvmState} {r d m b pid clk : Ptr} {e : Env} {rep dom terms authority : Raw}
    (h : View s r d m b pid clk e rep dom terms authority)

include h in
theorem inspected (t : SvmState) :
    inspect r d b pid s = .ok () t ↔
      (rep.signer = true ∧ Header e authority 88 0x9afdf9e918c5db2e ∧
       key authority 10 = dom.account.key ∧ key authority 42 = rep.account.key) ∧ t = s := by
  have hdr (u : SvmState) := GovernInput.record (e := e) (t := u) h.info h.id 88
    0x9afdf9e918c5db2e h.size (by rw [h.size];decide) 6001
  have a : readPubkey s (AccountView.dataPtr b+10) = readPubkey s (AccountView.keyPtr d) ↔
      key authority 10 = dom.account.key := GovernInput.linked h.info h.domain 10 (by rw [h.size];decide)
  have k : readPubkey s (AccountView.dataPtr b+42) = readPubkey s (AccountView.keyPtr r) ↔
      key authority 42 = rep.account.key := GovernInput.linked h.info h.reporter 42 (by rw [h.size];decide)
  have sign : (¬ s.mem (r+ABI.accIsSignerOffset) = 0) ↔ rep.signer = true := h.signed
  simp [inspect,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,requireSigner_ok_iff,
    requireKeyEq_ok_iff,hdr,h.signer,sign,a,and_assoc]
  grind

include h in
theorem permitted {t : SvmState} (frame : Frame s t 136) (u : SvmState) :
    permission (AccountView.dataPtr b) (AccountView.dataPtr m) clk t = .ok () u ↔
      (field authority 74 4 = field terms 42 4 ∧ byte authority 78 = 1 ∧ byte authority 87 = 1 ∧
        e.clock.time < FundingWire.int authority 79 8) ∧ u = t := by
  have im := (after h.info frame).bytes
  have ix := fields im (after h.market frame).bytes h.size h.ms
  have kind : t.mem (AccountView.dataPtr b+78) = byte authority 78 :=
    AccountImage.asByte im 78 (by rw [h.size];decide)
  have flag : t.mem (AccountView.dataPtr b+87) = byte authority 87 :=
    AccountImage.asByte im 87 (by rw [h.size];decide)
  have endTime : (t.readU64 (AccountView.dataPtr b+79)).toBitVec.toInt = FundingWire.int authority 79 8 :=
    OwnerDelegate.signedRead (read64 im 79 (by rw [h.size];decide))
  have tm := (h.clock.preserved (t := t) h.fit (fun _ lo _ => frame.keep _ (Nat.le_trans h.high lo))).now
  have rel := FundFresh.expiry _ (t.readU64 (AccountView.dataPtr b+79))
    (FundSampleGuard.unsigned tm h.positive).2
  rw [tm,endTime] at rel
  simp [permission,bind_ok_iff,require_ok_iff,ix,kind,flag,and_assoc]
  grind

include h in
theorem checked :
    Spec s (Fund.reporter r d m b pid clk s) 136
      (Governance.role e dom authority = true ∧ FundSampleHost.Reporter e.clock rep terms authority) := by
  have adr := GovernLookup.role (domainRaw := dom) h.info h.room h.lookup
  rw [parts]
  apply GovernCheck.change (before (inspected h)
    (combine adr (fun _ _ fr => asSpec (permitted h fr))))
  simp only [Header,Governance.role,FundSampleHost.Reporter,Bool.and_eq_true,beq_iff_eq,
    GovernContract.record_iff,GovernContract.Record,and_assoc]
  constructor
  · rintro ⟨sign,p,q,n,tag,v,dk,k,addr,ix,kind,flag,time⟩
    exact ⟨p,q,n,tag,v,addr,dk,sign,k,ix,kind,flag,time⟩
  · rintro ⟨p,q,n,tag,v,addr,dk,sign,k,ix,kind,flag,time⟩
    exact ⟨sign,p,q,n,tag,v,dk,k,addr,ix,kind,flag,time⟩

end Program.FundReporter
