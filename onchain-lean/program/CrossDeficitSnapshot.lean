import CrossDeficitQuote
import CrossDeficitLookup

namespace Program.CrossDeficitSnapshot
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open BankSlot (Slot)
open CollectSequence (bind)
open CrossDeficitPortfolio (witness)
variable {s t u : SvmState} {buf st risk d ctx ma p pid q now : Ptr} {sr rr : Row} {k : Key} {i : Nat}

open CrossDeficitQuote (valid verify Inputs)
open CrossDeficitPortfolio (snapshot riskAccount)

structure Found where
  pid : Ptr
  d : Ptr
  buf : Ptr
  st : Ptr
  risk : Ptr

def locate (ctx p : Ptr) : SolanaM Found := do
  let pid ← loadU64 ctx 0
  let d ← loadU64 ctx 8
  let buf ← stackAlloc 104
  storeU64 buf 48 0x74656b72616d
  Owner.seed buf 0 (buf+48) 6
  Owner.seed buf 16 p 4
  Owner.check ((← tryFindProgramAddress buf 2 pid (buf+64) (buf+96)) == 0)
  storeU64 buf 48 0x65746174736d
  let st ← Collect.lookup ctx buf 2
  let risk ← riskAccount ctx p
  return ⟨pid,d,buf,st,risk⟩

def authenticate (ctx p : Ptr) (f : Found) : SolanaM Ptr := do
  witness f.st f.pid 51 0xc2a4605fd77b7d00
  witness f.risk f.pid 243 0x0daa795200b17e82
  verify ctx p f.d f.buf f.st f.risk

theorem parts (ctx p : Ptr) :
    snapshot ctx p = (locate ctx p >>= authenticate ctx p) := by
  simp only [snapshot,locate,authenticate,verify,GovernRole.assoc,CreateInvoke.pureBind]

abbrev pass (rt : Runtime) (slot : UInt64) (b : Bundle) (i : Nat) (k : Key) (sr rr : Row) :=
  validWitness rt sr 51 0xc2a4605fd77b7d00 ∧ validWitness rt rr 243 0x0daa795200b17e82 ∧
  valid rt slot b i k sr rr

variable {f : Found}

theorem accepted (op : locate ctx (ma+UInt64.ofNat (154+96*i)) s = .ok f t)
    (im : Inputs t ctx ma f.d f.buf f.st f.risk rt slot b i k sr rr)
    (lo : t.stackSp.toNat ≤ ACC_MEM_LO.toNat) (id : Address.Stored t f.pid rt.env.program) :
    snapshot ctx (ma+UInt64.ofNat (154+96*i)) s = .ok q u ↔
      pass rt slot b i k sr rr ∧ q = dataPtr f.risk ∧ u = t := by
  have one (v : SvmState) := CrossDeficitWitness.accepted (t:=v) (r:=sr) (rt:=rt) (n:=51)
    (tag:=0xc2a4605fd77b7d00) lo im.state id (by decide)
  have two (v : SvmState) := CrossDeficitWitness.accepted (t:=v) (r:=rr) (rt:=rt) (n:=243)
    (tag:=0x0daa795200b17e82) lo im.quote id (by decide)
  rw [parts,bind op,authenticate,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨v,before,rest⟩
    obtain ⟨state,rfl⟩ := (one _).mp before
    obtain ⟨⟨⟩,w,risk,tail⟩ := (bind_ok_iff ..).mp rest
    obtain ⟨seen,rfl⟩ := (two _).mp risk
    obtain ⟨checked,rfl,rfl⟩ :=
      (CrossDeficitQuote.accepted im state.2.2.1 seen.2.2.1).mp tail
    exact ⟨⟨state,seen,checked⟩,rfl,rfl⟩
  · rintro ⟨⟨state,risk,verified⟩,rfl,rfl⟩
    exact ⟨_,(one _).mpr ⟨state,rfl⟩,(bind_ok_iff ..).mpr ⟨(),_,(two _).mpr ⟨risk,rfl⟩,
      (CrossDeficitQuote.accepted im state.2.2.1 risk.2.2.1).mpr ⟨verified,rfl,rfl⟩⟩⟩

theorem quote : CrossDeficitRule.quote rt slot b i k sr rr ↔ pass rt slot b i k sr rr ∧
    Portfolio.validLeg (RiskWire.readLeg b.ma.raw i) = true := by
  simp only [CrossDeficitRule.quote,pass,valid,and_assoc]

end Program.CrossDeficitSnapshot
