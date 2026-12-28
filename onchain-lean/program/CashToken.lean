import CashTail
import CreateDomainToken

namespace Program.CashToken
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck AccountImage

/-! The SPL program and mint checks are independent of token direction.
After the call both account records pass through the same check again. -/
def Token (a : Raw) (program mint authority : Key) :=
  a.account.writable = true ∧ a.account.program = program ∧
  a.data.length = 165 ∧ key a 0 = mint ∧ key a 32 = authority ∧ byte a 108 = 1

def Classic (r : Runtime) (t m : Raw) :=
  t.executable = true ∧ t.account.key = r.token ∧ m.account.program = r.token ∧
  m.data.length = 82 ∧ byte m 44 = 6 ∧ byte m 45 = 1

variable {s u : SvmState} {p tok mint authority : Ptr} {t m a : Raw}
    {k x y : Key} {r : Runtime}

theorem record (h : Image s p a) (sz : a.data.length = 165)
    (prog : Address.Stored s (AccountView.keyPtr tok) k)
    (asset : Address.Stored s (AccountView.keyPtr mint) x)
    (auth : Address.Stored s (AccountView.keyPtr authority) y) :
    Cash.tokenRecord p tok mint authority s = .ok () u ↔ Token a k x y ∧ u = s := by
  have own := keyEq
    (show KeyAt s (AccountView.ownerPtr p) a.account.program from h.info.program.bytes.data)
    (show KeyAt s (AccountView.keyPtr tok) k from prog.bytes.data)
  have first : readPubkey s (AccountView.dataPtr p) = readPubkey s (AccountView.keyPtr mint) ↔
      key a 0 = x := by
    simpa only [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] using linked h asset 0 (by omega)
  have second : readPubkey s (AccountView.dataPtr p+32) = readPubkey s (AccountView.keyPtr authority) ↔
      key a 32 = y := linked h auth 32 (by omega)
  have flag : s.mem (AccountView.dataPtr p+108) = byte a 108 := asByte h.bytes 108 (by omega)
  have w : (¬s.mem (p+ABI.accIsWritableOffset) = 0) ↔ a.account.writable = true := h.writable
  simp [Cash.tokenRecord,Owner.check,bind_ok_iff,OwnerContext.one,AccountView.dataLen,
    requireNonDup_ok_iff,requireWritable_ok_iff,requireKeyEq_ok_iff,require_ok_iff,
    h.info.marker,w,own,OwnerAdmission.readLength h.info 165 sz,first,second,Token,sz,and_assoc]
  grind

theorem classic (h : Image s mint m) (sz : m.data.length = 82)
    (prog : OwnerAdmission.Meta s tok t) (canonical : r.token = CreateDomainToken.classic)
    (exec : s.readU8 (tok+ABI.accIsExecutableOffset) ≠ 0 ↔ t.executable = true) :
    Cash.classic tok mint s = .ok () u ↔ Classic r t m ∧ u = s := by
  have addr : KeyAt s (AccountView.keyPtr tok) t.account.key := prog.address.bytes.data
  have own : KeyAt s (AccountView.ownerPtr mint) m.account.program := h.info.program.bytes.data
  have decimals : s.mem (AccountView.dataPtr mint+44) = byte m 44 := asByte h.bytes 44 (by omega)
  have init : s.mem (AccountView.dataPtr mint+45) = byte m 45 := asByte h.bytes 45 (by omega)
  simp [Cash.classic,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,Owner.check,require_ok_iff,
    CreateDomainToken.token addr,AccountView.isExecutable,requireKeyEq_ok_iff,AccountView.dataLen,
    h.info.marker,prog.marker,keyEq own addr,canonical,Classic,and_assoc,
    OwnerAdmission.readLength h.info 82 sz,decimals,init,sz]
  constructor
  · rintro ⟨k,x,a,d,i,rfl⟩
    exact ⟨exec.mp x,k,a.trans k,d,i,rfl⟩
  · rintro ⟨x,k,a,d,i,rfl⟩
    exact ⟨k,exec.mpr x,a.trans k.symm,d,i,rfl⟩

end Program.CashToken
