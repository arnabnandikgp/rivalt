import CrossDeficitWitness
import AdlPermitPrefix

namespace Program.CrossDeficitQuote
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

abbrev valid (rt : Runtime) (slot : UInt64) (b : Bundle) (i : Nat)
    (k : Key) (sr rr : Row) :=
  byte rr.raw 242 ≤ 1 ∧ current sr ∧ key sr.raw 10 = k ∧ linked rr b.d 11 ∧
  key rr.raw 43 = k ∧ field rr.raw 75 4 = market b i ∧
  TradeDecision.outcome sr.raw rr.raw slot.toNat rt.now = none

def verify (ctx p d buf st risk : Ptr) : SolanaM Ptr := do
  let a := dataPtr risk
  SolanaM.require ((← loadU8 a 242) <= 1) 6004
  SolanaM.require ((← loadU8 (dataPtr st) 8) == 7) 6027
  requireKeyEq (dataPtr st+10) (buf+64) 6027
  requireKeyEq (a+11) (keyPtr d) 6027
  requireKeyEq (a+43) (buf+64) 6027
  SolanaM.require ((← loadU32 a 75) == (← loadU32 p 0)) 6027
  TradeSnapshot.verify (dataPtr st) a (← loadU64 ctx 40) (← loadU64 ctx 72)
  return a

theorem index (im : BytesAt s ma b.ma.raw.data) (seen : BytesAt s (dataPtr risk) rr.raw.data)
    (room : 154+96*i+4 ≤ b.ma.raw.data.length) (size : rr.raw.data.length = 243) :
    s.readU32 (dataPtr risk+75) = s.readU32 (ma+UInt64.ofNat (154+96*i)) ↔
      field rr.raw 75 4 = market b i := by
  have j : (s.readU32 (dataPtr risk+75)).toNat = Wire.read rr.raw.data 75 4 :=
    read32 seen 75 (by omega)
  rw [← UInt32.toNat_inj,j,read32 im _ room]
  change decode (field rr.raw 75 4) = decode (market b i) ↔ _
  have f := (Output.recover (field rr.raw 75 4)).2
  have g := (Output.recover (market b i)).2
  rw [show (field rr.raw 75 4).length = 4 by simp [field,size]] at f
  rw [show (market b i).length = 4 by simp [market,field];omega] at g
  exact ⟨fun h => f.symm.trans ((congrArg (encode 4) h).trans g),congrArg decode⟩

structure Inputs (s : SvmState) (ctx ma d buf st risk : Ptr) (rt : Runtime) (slot : Ptr)
    (b : Bundle) (i : Nat) (k : Key) (sr rr : Row) : Prop where
  state : Slot s st sr.raw sr.funds
  quote : Slot s risk rr.raw rr.funds
  domain : Address.Stored s (keyPtr d) b.d.raw.account.key
  market : Address.Stored s (buf+64) k
  margin : BytesAt s ma b.ma.raw.data
  room : 154+96*i+4 ≤ b.ma.raw.data.length
  height : s.readU64 (ctx+40) = slot
  time : (s.readU64 (ctx+72)).toBitVec.toInt = rt.now

theorem accepted (im : Inputs s ctx ma d buf st risk rt slot b i k sr rr)
    (sl : sr.raw.data.length = 51) (sz : rr.raw.data.length = 243) :
    verify ctx (ma+UInt64.ofNat (154+96*i)) d buf st risk s = .ok q t ↔
      valid rt slot b i k sr rr ∧ q = dataPtr risk ∧ t = s := by
  have link : readPubkey s (dataPtr st+10) = readPubkey s (buf+64) ↔ key sr.raw 10 = k :=
    AccountImage.keyEq (AccountImage.asKey im.state.data 10 (by omega)) im.market.bytes.data
  have parent : readPubkey s (dataPtr risk+11) = readPubkey s (keyPtr d) ↔ key rr.raw 11 = b.d.raw.account.key :=
    AccountImage.keyEq (AccountImage.asKey im.quote.data 11 (by omega)) im.domain.bytes.data
  have hit : readPubkey s (dataPtr risk+43) = readPubkey s (buf+64) ↔ key rr.raw 43 = k :=
    AccountImage.keyEq (AccountImage.asKey im.quote.data 43 (by omega)) im.market.bytes.data
  have flag : s.mem (dataPtr risk+242) = byte rr.raw 242 := AccountImage.asByte im.quote.data 242 (by omega)
  have version : s.mem (dataPtr st+8) = byte sr.raw 8 := AccountImage.asByte im.state.data 8 (by omega)
  have mid := index (rr:=rr) (b:=b) im.margin im.quote.data im.room sz
  simp at mid
  simp [verify,valid,current,linked,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
    link,parent,hit,loadU64,rawLoadU64,loadU32,rawLoadU32,loadU8,rawLoadU8,and_assoc,
    -bind_pure_comp,require_ok_iff,pure_ok_iff,mid,flag,version,im.height,im.time,
    AdlPermitPrefix.accepted im.state.data (Nat.le_of_eq sl.symm) im.quote.data (Nat.le_of_eq sz.symm)]
  intros;exact and_comm

end Program.CrossDeficitQuote
