import CashVaultGate

namespace Program.CashAccountsRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck

structure Slots where
  o : Ptr
  d : Ptr
  m : Ptr
  l : Ptr
  mint : Ptr
  auth : Ptr
  v : Ptr
  w : Ptr
  tok : Ptr
  msg : Ptr
  pid : Ptr

structure Rows where
  o : Raw
  d : Raw
  m : Raw
  l : Raw
  mint : Raw
  auth : Raw
  v : Raw
  w : Raw
  tok : Raw

def rows (y : Rows) := [y.o,y.d,y.m,y.l,y.mint,y.auth,y.v,y.w,y.tok]

def signer (p : Slots) : SolanaM Unit := do
  requireNonDup p.o
  requireSigner p.o

abbrev dom (p : Slots) := Create.domainRecord p.d p.pid
abbrev margin (p : Slots) := Owner.requireMargin p.o p.m p.pid 6005
abbrev ledger (p : Slots) := Cash.ledgerRecord p.l p.d p.pid
abbrev bindDomain (p : Slots) :=
  requireKeyEq (AccountView.dataPtr p.m+10) (AccountView.keyPtr p.d) Err.invalidAccountData

def checkTokens (p : Slots) : SolanaM Unit := do
  Cash.tokenRecord p.v p.tok p.mint p.auth
  Cash.tokenRecord p.w p.tok p.mint p.o

abbrev keys (p : Slots) := Cash.vaultKeys p.auth p.v p.mint p.pid (AccountView.dataPtr p.d)

def inspect (p : Slots) : SolanaM Unit := do
  signer p
  dom p
  margin p
  bindDomain p
  ledger p
  Cash.classic p.tok p.mint
  checkTokens p
  keys p

def Tokens (y : Rows) :=
  CashToken.Token y.v y.tok.account.key y.mint.account.key y.auth.account.key ∧
  CashToken.Token y.w y.tok.account.key y.mint.account.key y.o.account.key

def Allowed (r : Runtime) (y : Rows) :=
  y.o.signer = true ∧ CashPrincipal.Domain r y.d ∧ OwnerContract.Active r y.o y.m ∧
  key y.m 10 = y.d.account.key ∧ CashLedgerGate.Ledger r y.d y.l ∧
  CashToken.Classic r y.tok y.mint ∧ Tokens y ∧ CashVaultGate.Allowed r y.d y.mint y.auth y.v

structure Images (s : SvmState) (p : Slots) (r : Runtime) (y : Rows) : Prop where
  id : Address.Stored s p.pid r.clearing
  canonical : r.token = CreateDomainToken.classic
  owner : OwnerAdmission.Meta s p.o y.o
  signed : s.readU8 (p.o+ABI.accIsSignerOffset) ≠ 0 ↔ y.o.signer = true
  authority : OwnerAdmission.Meta s p.auth y.auth
  token : OwnerAdmission.Meta s p.tok y.tok
  exec : s.readU8 (p.tok+ABI.accIsExecutableOffset) ≠ 0 ↔ y.tok.executable = true
  flag : s.stackSp.toNat ≤ (p.tok+ABI.accIsExecutableOffset).toNat
  d : Image s p.d y.d
  m : Image s p.m y.m
  l : Image s p.l y.l
  mint : Image s p.mint y.mint
  v : Image s p.v y.v
  w : Image s p.w y.w
  ds : y.d.data.length = 82
  ms : y.m.data.length = 1698
  ls : y.l.data.length = 76
  fs : y.mint.data.length = 82
  vs : y.v.data.length = 165
  ws : y.w.data.length = 165

structure Responses (s : SvmState) (p : Slots) (r : Runtime) (y : Rows) : Prop where
  d : r.derive (.domain (CashPrincipal.id y.d)) (byte y.d 9) = GovernLookup.domainResult s p.d p.pid
  m : ∀ u, dom p s = .ok () u → r.derive (OwnerAdmission.parentSeed y.o y.m) (byte y.m 9) =
    Address.margin u p.o p.m p.pid
  l : ∀ u, dom p s = .ok () u → ∀ t, margin p u = .ok () t →
    r.derive (.cash (CashPrincipal.id y.d) 0) (byte y.l 9) = CashLedgerGate.answer t p.l p.d p.pid
  keys : ∀ u, dom p s = .ok () u → ∀ t, margin p u = .ok () t → ∀ v, ledger p t = .ok () v →
    CashVaultGate.Answers v p.auth p.mint p.pid (AccountView.dataPtr p.d) r y.d y.mint

variable {s t : SvmState} {p : Slots} {r : Runtime} {y : Rows}

theorem signed (h : Images s p r y) :
    signer p s = .ok () t ↔ y.o.signer = true ∧ t = s := by
  simp [signer,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,requireSigner_ok_iff,h.owner.marker]
  have sig : (¬s.mem (p.o+ABI.accIsSignerOffset) = 0) ↔ y.o.signer = true := h.signed
  grind

theorem tokens (v : Image s p.v y.v) (w : Image s p.w y.w)
    (vs : y.v.data.length = 165) (ws : y.w.data.length = 165)
    (prog : Address.Stored s (AccountView.keyPtr p.tok) y.tok.account.key)
    (asset : Address.Stored s (AccountView.keyPtr p.mint) y.mint.account.key)
    (auth : Address.Stored s (AccountView.keyPtr p.auth) y.auth.account.key)
    (owner : Address.Stored s (AccountView.keyPtr p.o) y.o.account.key) :
    checkTokens p s = .ok () t ↔ Tokens y ∧ t = s := by
  rw [checkTokens,bind_ok_iff,OwnerContext.one,Tokens]
  constructor
  · rintro ⟨u,first,last⟩
    obtain ⟨a,rfl⟩ := (CashToken.record v vs prog asset auth).mp first
    obtain ⟨b,rfl⟩ := (CashToken.record w ws prog asset owner).mp last
    exact ⟨⟨a,b⟩,rfl⟩
  · rintro ⟨⟨a,b⟩,rfl⟩
    exact ⟨_,(CashToken.record v vs prog asset auth).mpr ⟨a,rfl⟩,
      (CashToken.record w ws prog asset owner).mpr ⟨b,rfl⟩⟩

end Program.CashAccountsRead
