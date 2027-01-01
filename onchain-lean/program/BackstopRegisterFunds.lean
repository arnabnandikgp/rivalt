import BackstopRegisterStage

namespace Program.BackstopRegisterFunds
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
open MarketReservesRule (price)
open BackstopRegisterPlan (Found)
open BackstopRegisterStage (Conditions Result Lookup opened)
open CreateBank (funds)
open MarketReservesPay (Valid)

/-- Address, rent and System services on exactly the calls reached. -/
structure Bank (s : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes) (f : Fixed) : Prop where
  root : Lookup s q rt msg f .root
  pos : ∀ rb u, opened q .root s = .ok rb u → Lookup u q rt msg f .pos
  cap : ∀ rb u pb v, opened q .root s = .ok rb u → opened q .pos u = .ok pb v →
    Lookup v q rt msg f .cap

structure Trace (s u v t : SvmState) (q : Slots) (k : Bumps) : Prop where
  root : opened q .root s = .ok k.root u
  pos : opened q .pos u = .ok k.pos v
  cap : opened q .cap v = .ok k.cap t

structure Paid (s u v t : SvmState) (q : Slots) (rt : Runtime) (f : Fixed) : Prop where
  root : Result s u q rt f .root
  pos : Result u v q rt f .pos
  cap : Result v t q rt f .cap
  debit : funds t q.o = f.o.funds.toNat - total rt f

variable (bank : Bank s q rt msg f) (head : header rt f) (initial : funds s q.o = f.o.funds.toNat)
include head

theorem valid : Valid f.o f.sys := ⟨head.1.2.1,head.1.2.2.1,head.2.2⟩

include bank initial

theorem applied (op : Trace s u v t q k) :
    Found rt msg f k ∧ payable rt f ∧ Paid s u v t q rt f := by
  have ok := valid head
  obtain ⟨hr,root⟩ := BackstopRegisterStage.applied bank.root ok op.root
  obtain ⟨hp,pos⟩ := BackstopRegisterStage.applied (bank.pos _ _ op.root) ok op.pos
  obtain ⟨hc,cap⟩ := BackstopRegisterStage.applied (bank.cap _ _ _ _ op.root op.pos) ok op.cap
  have l0 : funds u q.o = funds s q.o - price rt f.root 1698 := (BackstopRegisterStage.paid root hr).1
  have l1 : funds v q.o = funds u q.o - price rt f.pos 157 := (BackstopRegisterStage.paid pos hp).1
  have l2 : funds t q.o = funds v q.o - price rt f.cap 127 := (BackstopRegisterStage.paid cap hc).1
  have j0 : price rt f.root 1698 ≤ funds s q.o := hr.2.2
  have j1 : price rt f.pos 157 ≤ funds u q.o := hp.2.2
  have j2 : price rt f.cap 127 ≤ funds v q.o := hc.2.2
  exact ⟨⟨hr.1,hp.1,hc.1⟩,⟨hr.2.1,hp.2.1,hc.2.1,by unfold total;omega⟩,
    ⟨root,pos,cap,by unfold total;omega⟩⟩

theorem possible (hit : Found rt msg f k) (can : payable rt f) :
    ∃ u v t, Trace s u v t q k := by
  have ok := valid head
  obtain ⟨rkey,pkey,ckey⟩ := hit
  obtain ⟨er,ep,ec,budget⟩ := can
  unfold total at budget
  have hr : Conditions s q rt msg f .root k.root :=
    ⟨rkey,er,by change price rt f.root 1698 ≤ _;omega⟩
  obtain ⟨u,openR⟩ := BackstopRegisterStage.possible bank.root ok hr
  have l0 : funds u q.o = funds s q.o - price rt f.root 1698 :=
    (BackstopRegisterStage.paid (BackstopRegisterStage.applied bank.root ok openR).2 hr).1
  have hp : Conditions u q rt msg f .pos k.pos :=
    ⟨pkey,ep,by change price rt f.pos 157 ≤ _;omega⟩
  have sp := bank.pos _ _ openR
  obtain ⟨v,openP⟩ := BackstopRegisterStage.possible sp ok hp
  have l1 : funds v q.o = funds u q.o - price rt f.pos 157 :=
    (BackstopRegisterStage.paid (BackstopRegisterStage.applied sp ok openP).2 hp).1
  have hc : Conditions v q rt msg f .cap k.cap :=
    ⟨ckey,ec,by change price rt f.cap 127 ≤ _;omega⟩
  obtain ⟨t,openC⟩ := BackstopRegisterStage.possible (bank.cap _ _ _ _ openR openP) ok hc
  exact ⟨u,v,t,openR,openP,openC⟩

end Program.BackstopRegisterFunds
