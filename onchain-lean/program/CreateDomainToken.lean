import CreateDomainHost

namespace Program.CreateDomainToken
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance AccountImage CreateDomainHost

/-! The vault must use the classic Token Program. Link the executable
program key and the mint owner to the same canonical host key. -/

abbrev classic : Key := 0xa900ff7e85f58c3a91375b5fed85b41cac79ebce46e1cbd993a165d7e1f6dd06

theorem token {s t : SvmState} {p : Ptr} {k : Key}
    (a : KeyAt s (AccountView.keyPtr p) k) :
    CPI.checkTokenProg p s = .ok () t ↔ k = classic ∧ t = s := by
  rw [← CreateFresh.literal a ⟨CPI.TOKEN_PROG_W0,CPI.TOKEN_PROG_W1,CPI.TOKEN_PROG_W2,
    CPI.TOKEN_PROG_W3⟩ classic (by decide)]
  constructor
  · intro ok
    obtain ⟨rfl,w,x,y,z⟩ := CPI.checkTokenProg_sound _ _ _ ok
    simp [readPubkey,show t.readU64 (AccountView.keyPtr p) = CPI.TOKEN_PROG_W0 by simpa using w,x,y,z]
  · rintro ⟨key,rfl⟩
    simp only [readPubkey,Pubkey.mk.injEq] at key
    obtain ⟨w,x,y,z⟩ := key
    simp [CPI.checkTokenProg,bind_ok_iff,require_ok_iff,w,x,y,z,and_assoc]

def check (mint tok : Ptr) : SolanaM Unit := do
  requireNonDup mint
  requireNonDup tok
  CPI.checkTokenProg tok
  Owner.check (← AccountView.isExecutable tok)
  requireKeyEq (AccountView.ownerPtr mint) (AccountView.keyPtr tok)
  Owner.check ((← AccountView.dataLen mint) == 82)

structure Image (s : SvmState) (mint tok : Ptr) (e : Env) (m t : Raw) : Prop where
  canonical : e.runtime.token = classic
  mintInfo : OwnerAdmission.Meta s mint m
  program : OwnerAdmission.Meta s tok t
  executable : s.readU8 (tok+ABI.accIsExecutableOffset) ≠ 0 ↔ t.executable = true
  size : m.data.length < 2^64

theorem checked {s u : SvmState} {mint tok : Ptr} {e : Env} {m t : Raw}
    (h : Image s mint tok e m t) :
    check mint tok s = .ok () u ↔ Token e m t ∧ u = s := by
  have addr : KeyAt s (AccountView.keyPtr tok) t.account.key := h.program.address.bytes.data
  have owner : KeyAt s (AccountView.ownerPtr mint) m.account.program := h.mintInfo.program.bytes.data
  have len := OwnerAdmission.readLength h.mintInfo (UInt64.ofNat m.data.length)
    (by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.size])
  have size : s.readU64 (mint+ABI.accDataLenOffset) = 82 ↔ m.data.length = 82 := by
    rw [len,← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.size]
    rfl
  simp [check,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,Owner.check,require_ok_iff,
    token addr,AccountView.isExecutable,requireKeyEq_ok_iff,AccountView.dataLen,
    h.mintInfo.marker,h.program.marker,keyEq owner addr,h.canonical,CreateDomainHost.Token,and_assoc]
  constructor
  · rintro ⟨key,ex,own,rfl,n⟩
    exact ⟨h.executable.mp ex,key,own.trans key,size.mp n,rfl⟩
  · rintro ⟨ex,key,own,n,rfl⟩
    exact ⟨key,h.executable.mpr ex,own.trans key.symm,rfl,size.mpr n⟩

end Program.CreateDomainToken
