import CashAdmission

namespace Program.CashDecoded
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry

def tag (withdraw : Bool) : Bytes :=
  if withdraw then [183,18,70,156,148,109,161,34] else [242,35,198,137,82,225,242,182]

def request (ix : Bytes) (w : Bool) := ix.length = 16 ∧ ix.take 8 = tag w

def amount (ix : Bytes) := UInt64.ofNat (Wire.read ix 8 8)

def context (y : Rows) : Context :=
  { owner := y.o.account.key, signed := y.o.signer, domain := y.d.account
    domainId := CashPrincipal.id y.d, domainBump := byte y.d 9, domainVersion := byte y.d 8
    domainMint := key y.d 12, domainVault := key y.d 44, margin := y.m.account
    marginId := UInt32.ofNat (Wire.read y.m.data 74 4), marginBump := byte y.m 9
    marginVersion := byte y.m 8, marginOwner := key y.m 42, marginDomain := key y.m 10
    closed := byte y.m 82, ledger := y.l.account, ledgerBump := byte y.l 9
    ledgerVersion := byte y.l 8, ledgerDomain := key y.l 10
    shard := UInt16.ofNat (Wire.read y.l.data 42 2), mint := y.mint.account
    authority := y.auth.account.key, signerBump := byte y.d 77
    vault := ⟨y.v.account,key y.v 0,key y.v 32⟩, vaultBump := byte y.d 76
    wallet := ⟨y.w.account,key y.w 0,key y.w 32⟩
    tokenProgram := y.tok.account.key, executable := y.tok.executable }

def balances (y : Rows) : Balances :=
  ⟨⟨word y.m 83,word y.l 44,word y.l 52,word y.l 60,word y.v 64⟩,
    word y.w 64,word y.l 68,word y.m 101⟩

def input (y : Rows) (ix : Bytes) (w : Bool) : CashWire.Input :=
  ⟨context y,balances y,amount ix,w⟩

def Records (y : Rows) :=
  y.d.data.length = 82 ∧ y.d.data.take 8 = [167,191,231,63,146,41,115,27] ∧
  y.m.data.length = 1698 ∧ y.m.data.take 8 = [152,17,142,195,80,196,161,48] ∧
  y.l.data.length = 76 ∧ y.l.data.take 8 = [127,58,92,88,165,5,130,155] ∧
  y.mint.data.length = 82 ∧ byte y.mint 45 = 1 ∧ byte y.mint 44 = 6 ∧
  y.v.data.length = 165 ∧ y.w.data.length = 165 ∧ Wire.read y.m.data 150 4 ≤ 16

def Clear (m : Raw) :=
  word m 91 = 0 ∧ word m (154 + Wire.read m.data 150 4 * 96) = 0 ∧
  (List.range (Wire.read m.data 150 4)).all (slotClear m) = true

theorem parse {ix : Bytes} {w : Bool} (req : request ix w) (y : Rows) (clear : Bool)
    (i : CashWire.Input) :
    parseBase ix (rows y) clear = some i ↔ Records y ∧
      ((w && clear) = true → Clear y.m) ∧ input y ix w = i := by
  obtain ⟨n,sel⟩ := req
  have wtag : (ix.take 8 == [183,18,70,156,148,109,161,34]) = w := by
    rw [sel];cases w <;> decide
  have either : (w || (ix.take 8 == [242,35,198,137,82,225,242,182])) = true := by
    rw [sel];cases w <;> decide
  unfold parseBase
  simp only [rows,n,wtag,either,beq_self_eq_true]
  by_cases yes : (w && clear) = true
  · simp [yes,guard,Option.bind_eq_some_iff,Records,Clear,input,context,balances,amount,
      CashPrincipal.id,and_assoc]
  · simp [yes,guard,Option.bind_eq_some_iff,Records,input,context,balances,amount,
      CashPrincipal.id,and_assoc]

end Program.CashDecoded
