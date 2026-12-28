import FundSampleTransition
import ObserveAccess

namespace Program.FundSnapshot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck

/-! Both funding instructions check the same snapshot identity and funded
profile. Only finalization separately requires the snapshot writable. -/
def inspect (d m a pid : Ptr) : SolanaM Unit := do
  Govern.record a pid 243 0x0daa795200b17e82
  let snap := AccountView.dataPtr a
  requireKeyEq (snap+11) (AccountView.keyPtr d) 6004
  requireKeyEq (snap+43) (AccountView.keyPtr m)
  SolanaM.require ((← loadU32 snap 75) == (← loadU32 (AccountView.dataPtr m) 42) && (← loadU8 snap 10) == 2) 6004
  Owner.check ((← loadU8 snap 242) <= 1)

theorem parts (d m a pid : Ptr) :
    Fund.snapshot d m a pid =
      (inspect d m a pid >>= fun _ => GovernLookup.riskKey d m a pid) := by
  simp only [inspect,GovernRole.assoc]
  rfl

theorem inspected {s : SvmState} {dom market acc pid : Ptr} {e : Env} {d m a : Raw}
    (im : Image s acc a) (mi : Image s market m)
    (id : Address.Stored s pid e.runtime.clearing)
    (domainKey : Address.Stored s (AccountView.keyPtr dom) d.account.key)
    (asize : a.data.length = 243) (ms : m.data.length = 83) (t : SvmState) :
    inspect dom market acc pid s = .ok () t ↔
      (Header e a 243 0x0daa795200b17e82 ∧
       key a 11 = d.account.key ∧ key a 43 = m.account.key ∧ field a 75 4 = field m 42 4 ∧
       byte a 10 = 2 ∧ byte a 242 ≤ 1) ∧ t = s := by
  have header := fun t => GovernInput.record (e := e) (t := t) im id 243 0x0daa795200b17e82
    asize (by omega)
  have profile : s.mem (AccountView.dataPtr acc+10) = byte a 10 :=
    AccountImage.asByte im.bytes 10 (by omega)
  have x : readPubkey s (AccountView.dataPtr acc+11) = readPubkey s (AccountView.keyPtr dom) ↔
      key a 11 = d.account.key := GovernInput.linked im domainKey 11 (by omega)
  have y : readPubkey s (AccountView.dataPtr acc+43) = readPubkey s (AccountView.keyPtr market) ↔
      key a 43 = m.account.key := GovernInput.linked im mi.info.address 43 (by omega)
  have index  := GovernRisk.fields im.bytes mi.bytes asize ms
  have flag : s.mem (AccountView.dataPtr acc+242) = byte a 242 :=
    AccountImage.asByte im.bytes 242 (by omega)
  simp [inspect,bind_ok_iff,OwnerContext.one,header,profile,requireKeyEq_ok_iff,
    x,y,Owner.check,loadU32,rawLoadU32,loadU8,rawLoadU8,require_ok_iff,index,flag,and_assoc]

theorem snapshot {s : SvmState} {d m a pid : Ptr} {e : Env} {dom terms snap : Raw}
    (h : ObserveAccess.Risk s d m a pid e dom terms snap) :
    Spec s (Fund.snapshot d m a pid s) 112 (Governance.risk e dom terms snap ∧ byte snap 10 = 2) := by
  have guard := inspected (e := e) (d := dom) h.account h.market h.id h.domain h.len h.ms
  have addr := GovernLookup.risk (domainRaw := dom) (marketRaw := terms) h.account h.room h.address
  rw [parts]
  apply GovernCheck.change (before guard addr)
  simp only [Header,Governance.risk,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,
    GovernContract.record_iff,GovernContract.Record,and_assoc]
  constructor
  · rintro ⟨pr,ex,sz,tag,ver,x,y,j,w,b,adr⟩
    exact ⟨pr,ex,sz,tag,ver,adr,x,y,j,b,w⟩
  · rintro ⟨pr,ex,sz,tag,ver,adr,x,y,j,b,w⟩
    exact ⟨pr,ex,sz,tag,ver,x,y,j,w,b,adr⟩

end Program.FundSnapshot
