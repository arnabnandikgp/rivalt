import DefaultPendingWire
import AdlPermitAddress

namespace Program.DefaultPendingFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultPendingRule
open DefaultPendingWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open JournalOpenSpace (Parent)
open GovernInput (Frame keyAfter)

structure Data (s : SvmState) (q : Slots) (b : Bundle) : Prop where
  g : Address.Stored s (keyPtr q.g) b.g.raw.account.key
  d : Parent s q.d b.d
  m : Parent s q.m b.m
  st : Parent s q.st b.st
  risk : Parent s q.risk b.risk
  ma : Parent s q.ma b.ma
  ip : Parent s q.ip b.ip
  l : Parent s q.l b.l
  r : Parent s q.r b.r

theorem Data.later {used : Nat} (im : Data s q b) (fr : Frame s t used) : Data t q b :=
  ⟨keyAfter im.g fr,im.d.later fr,im.m.later fr,im.st.later fr,
    im.risk.later fr,im.ma.later fr,im.ip.later fr,im.l.later fr,im.r.later fr⟩

structure Width (b : Bundle) : Prop where
  d : 82 ≤ b.d.raw.data.length
  m : 83 ≤ b.m.raw.data.length
  st : 51 ≤ b.st.raw.data.length
  risk : 243 ≤ b.risk.raw.data.length
  ma : 162 ≤ b.ma.raw.data.length
  ip : 157 ≤ b.ip.raw.data.length
  l : 64 ≤ b.l.raw.data.length
  r : 124 ≤ b.r.raw.data.length

/-- Reuse the common account and membership checks by projecting only
the roles they read. Both unused positions refer to the risk entry. -/
def ptrs (q : Slots) : AdlPermitWire.Slots :=
  ⟨q.g,q.d,q.m,q.st,q.risk,q.risk,q.risk,q.ma,q.ip,q.l,q.r,q.dst,q.sys,q.first,q.pid,q.ix,q.len⟩

def raw (b : Bundle) : AdlPermitRule.Bundle :=
  ⟨b.g,b.d,b.m,b.st,b.risk,b.risk,b.risk,b.ma,b.ip,b.l,b.r,b.dst,b.sys⟩

theorem Data.common (im : Data s q b) : AdlPermitFields.Data s (ptrs q) (raw b) :=
  ⟨im.g,im.d,im.m,im.st,im.risk,im.risk,im.risk,im.ma,im.ip,im.l,im.r⟩

theorem Width.common (w : Width b) : AdlPermitFields.Width (raw b) :=
  ⟨w.d,w.m,w.st,by have := w.risk;change 88 ≤ b.risk.raw.data.length;omega,w.risk,
    by have := w.risk;change 198 ≤ b.risk.raw.data.length;omega,w.ma,w.ip,w.l,w.r⟩

theorem width (h : header rt b) : Width b := by
  obtain ⟨⟨_,_,d,m,st,risk,_,_⟩,⟨ma,_,ip,l,r⟩,_⟩ := h
  exact ⟨d.2.2.1,m.2.2.1,st.2.2.1,risk.2.2.1,ma.2.2.1,ip.2.2.1,l.2.2.1,r.2.2.1⟩

open AdlPermitFields (markets)

def stateFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.st+10) (keyPtr q.m) 2001
  let status ← loadU8 (dataPtr q.st) 50
  SolanaM.require ((← loadU8 (dataPtr q.st) 8) == 7 && status >= 2) 6007

abbrev stateRel (b : Bundle) :=
  linked b.st b.m 10 ∧ current b.st ∧ byte b.st.raw 50 ≥ 2

theorem stateTest (im : Data s q b) (w : Width b) (t : SvmState) :
    stateFields q s = .ok () t ↔ stateRel b ∧ t = s := by
  have := w.st
  have lk10 : AccountImage.KeyAt s (dataPtr q.st+10) (key b.st.raw 10) :=
    AccountImage.asKey im.st.bytes 10 (by omega)
  have v8 : s.mem (dataPtr q.st+8) = byte b.st.raw 8 :=
    AccountImage.asByte im.st.bytes 8 (by omega)
  have v50 : s.mem (dataPtr q.st+50) = byte b.st.raw 50 :=
    AccountImage.asByte im.st.bytes 50 (by omega)
  simp [stateFields,stateRel,linked,current,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,
    AccountImage.keyEq lk10 im.m.key.bytes.data,v8,v50,and_assoc]
  <;> grind

def snapshotFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.risk+11) (keyPtr q.d) 2001
  requireKeyEq (dataPtr q.risk+43) (keyPtr q.m) 2001
  SolanaM.require ((← loadU8 (dataPtr q.risk) 8) == 7 && (← loadU32 (dataPtr q.risk) 75) == (← loadU32 (dataPtr q.m) 42)) 6004

abbrev snapshotRel (b : Bundle) :=
  linked b.risk b.d 11 ∧ linked b.risk b.m 43 ∧ current b.risk ∧ field b.risk.raw 75 4 = mid b

theorem snapshotTest (im : Data s q b) (w : Width b) (t : SvmState) :
    snapshotFields q s = .ok () t ↔ snapshotRel b ∧ t = s := by
  have := w.risk
  have lk11 : AccountImage.KeyAt s (dataPtr q.risk+11) (key b.risk.raw 11) :=
    AccountImage.asKey im.risk.bytes 11 (by omega)
  have lk43 : AccountImage.KeyAt s (dataPtr q.risk+43) (key b.risk.raw 43) :=
    AccountImage.asKey im.risk.bytes 43 (by omega)
  have v8 : s.mem (dataPtr q.risk+8) = byte b.risk.raw 8 :=
    AccountImage.asByte im.risk.bytes 8 (by omega)
  have idEq : s.readU32 (dataPtr q.risk+75) = s.readU32 (dataPtr q.m+42) ↔
      field b.risk.raw 75 4 = mid b := markets (x:=b.risk.raw) (y:=b.m.raw) 75
    im.risk.bytes im.m.bytes (by omega) w.m
  simp [snapshotFields,snapshotRel,linked,current,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,loadU32,rawLoadU32,idEq,
    AccountImage.keyEq lk11 im.d.key.bytes.data,AccountImage.keyEq lk43 im.m.key.bytes.data,v8,and_assoc]
  <;> grind

end Program.DefaultPendingFields
