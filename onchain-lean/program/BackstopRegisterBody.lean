import BackstopRegisterStored

namespace Program.BackstopRegisterBody
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BackstopRegisterRule
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {f : Fixed} {k : Bumps}
open BackstopRegisterWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open BackstopRegisterSpace (Layout)
open BackstopRegisterReady (Ready Assets)
open BackstopRegisterPost (Effect)
open FundChunk (Chunk part)
open Creation (zeros)
open Governance (asBytes)
open MarketReservesFrame (Window)
open CollectLogLevel (Stable bind copy)
open BackstopRegisterWriters (Root Pos Cap)
open BackstopRegisterOutput (Output Writes)
open FundBuffer (Source)
open OwnerTriple (logged)
open BackstopRegisterOutput (save)
open BackstopRegisterEvents (emit)
open BackstopRegisterPost (reserve)
open BackstopRegisterWire (finish)
open GovernProof (Success)
open BackstopRegisterFunds (Trace Paid)
open MarketReservesFrame (Record)
open MarketReservesSpace (Zone)
open BankSetupMap (Outside)
open CreateBank (funds)
open BackstopRegisterStored (Written)
open BackstopRegisterWire (body route)
open BackstopRegisterAuthority (Responses run)
open BackstopRegisterPlan (Found)
open BackstopRegisterHeader (Images)
open BankWire (message)
variable {n : Ptr}

/-- System and PDA services are required only after the header succeeds.
Address checks consume 472 bytes, then the two event buffers consume 480.
The runtime supplies a stable slot across System calls. -/
structure Service (s : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes) (f : Fixed) : Prop where
  bank : BackstopRegisterFunds.Bank s q rt msg f
  rate : rt.rate = s.rent.lamportsPerByteYear.toNat
  queries : ∀ a b c k, Trace s a b c q k → Responses c q rt f ∧
    952 ≤ c.stackSp.toNat ∧ c.stackSp.toNat % 8 = 0 ∧ c.slot = s.slot

structure Linked (s : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes) (f : Fixed) : Prop where
  svc : Service s q rt msg f
  layout : Layout q f
  head : header rt f
  images : Images s q rt f
  ix : BytesAt s q.ix msg

theorem path : body q len n s = .ok () t ↔ ∃ a b c k u,
    Trace s a b c q k ∧ run q c = .ok () u ∧ 44 ≤ len.toNat ∧ n = 11 ∧ finish q k u = .ok () t := by
  simp only [body,bind_ok_iff,OwnerContext.one,require_ok_iff,decide_eq_true_eq,ge_iff_le,
    UInt64.le_iff_toNat_le,beq_iff_eq]
  constructor
  · rintro ⟨rb,a,first,pb,b,second,cb,c,third,u,auth,_,⟨wide,rfl⟩,op⟩
    split at op
    · next count => exact ⟨a,b,c,⟨rb,pb,cb⟩,_,⟨first,second,third⟩,auth,wide,count,op⟩
    · obtain ⟨_,v,_,bad⟩ := (bind_ok_iff ..).mp op
      exact False.elim (BackstopRegisterWire.scan _ _ _ _ bad)
  · rintro ⟨a,b,c,k,u,tr,auth,wide,rfl,op⟩
    exact ⟨k.root,a,tr.root,k.pos,b,tr.pos,k.cap,c,tr.cap,u,auth,u,⟨wide,rfl⟩,by rw [ite_eq_left rfl];exact op⟩

variable (h : Linked s q rt msg f)
include h

theorem balance : funds s q.o = f.o.funds.toNat :=
  congrArg UInt64.toNat h.images.o.balance

theorem afterCalls {a b c : SvmState} (tr : Trace s a b c q k) :
    Found rt msg f k ∧ payable rt f ∧ Paid s a b c q rt f ∧ Ready c q rt msg f ∧
    GovernCheck.Spec c (run q c) 472 (parents rt f) ∧
    952 ≤ c.stackSp.toNat ∧ c.stackSp.toNat % 8 = 0 ∧ c.slot = s.slot := by
  obtain ⟨found,pay,paid⟩ := BackstopRegisterFunds.applied h.svc.bank h.head (balance h) tr
  have ready := BackstopRegisterReady.ready h.layout h.images h.ix paid
  obtain ⟨svc,room,align,slot⟩ := h.svc.queries _ _ _ _ tr
  exact ⟨found,pay,paid,ready,
    BackstopRegisterAuthority.checked ready.parents h.head svc (by omega),room,align,slot⟩

theorem applied (sz : msg.length = len.toNat) (op : body q len n s = .ok () t) :
    n = 11 ∧ payable rt f ∧ parents rt f ∧ 44 ≤ msg.length ∧ allowed msg f ∧
      ∃ k, Found rt msg f k ∧ Written s t q rt msg f k := by
  obtain ⟨a,b,c,k,u,tr,auth,wide,count,done⟩ := path.mp op
  obtain ⟨found,pay,paid,ready,check,room,align,clock⟩ := afterCalls h tr
  have fr := check.frame u auth
  have next := Ready.later h.layout ready fr
  have level := fr.level
  obtain ⟨ok,out,logs⟩ :=
    BackstopRegisterFinish.applied h.layout next h.head (by omega) (by omega) (by omega) done
  exact ⟨count,pay,check.iff.mp ⟨u,auth⟩,by omega,ok,k,found,
    BackstopRegisterStored.written h.layout (balance h) tr paid clock fr next out logs⟩

theorem possible (sz : msg.length = len.toNat) (pay : payable rt f) (par : parents rt f)
    (wide : 44 ≤ msg.length) (ok : allowed msg f) (hit : Found rt msg f k) :
    Success (body q len 11 s) := by
  obtain ⟨a,b,c,tr⟩ := BackstopRegisterFunds.possible h.svc.bank h.head (balance h) hit pay
  obtain ⟨_,_,_,ready,check,room,align,_⟩ := afterCalls h tr
  obtain ⟨u,auth⟩ := check.iff.mpr par
  have fr := check.frame u auth
  have next := Ready.later h.layout ready fr
  have level := fr.level
  obtain ⟨t,done,_,_⟩ :=
    BackstopRegisterFinish.possible h.layout next h.head wide (by omega) (by omega) ok k
  exact ⟨t,path.mpr ⟨a,b,c,k,u,tr,auth,by omega,rfl,done⟩⟩

end Program.BackstopRegisterBody
