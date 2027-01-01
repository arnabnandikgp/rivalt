import MarketReservesSigned

namespace Program.MarketReservesStored
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (Bundle Bumps)
open MarketReservesWire (Slots slots)
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (asBytes)
variable {s t u v w : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {b : Bundle}
    {rt : StartRule.Runtime} {rest : List Row} {q : Slots} {k : Bumps}
open MarketReservesRule (insurance fees settlement vault total price)
open MarketReservesSpace (Layout)
open MarketReservesAccount (Inputs Allocations credit)
open MarketReservesFrame (Window Record)
open MarketReservesFinish (Saved)
open MarketReservesService (Ready)
open MarketReservesEffect (Effect)
open MarketReservesFunds (Paid)
open BankSetupMap (Outside)
open CreateBank (funds)
variable {i f : SvmState}

structure Records (t : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) (k : Bumps) : Prop where
  vault : Record t q.vault CreateDomainToken.classic 165 (credit rt b.vault 165) (vault b)
  ins : Record t q.ins rt.env.program 92 (credit rt b.ins 92) (insurance b k)
  fees : Record t q.fees rt.env.program 69 (credit rt b.fees 69) (fees b k)
  pool : Record t q.pool rt.env.program 88 (credit rt b.pool 88) (settlement b k)

theorem records (a : Allocations s q rt b) (lay : Layout q b)
    (store : Saved s t q b k) : Records t q rt b k := by
  obtain ⟨u,v,c1,c2,c3⟩ := store.writes
  have vi := lay.vi
  have io := lay.ins.data
  have fi := lay.ifee
  have fo := lay.fees.data
  have fp := lay.fp
  have po := lay.pool.data
  have hi := (dataPtr q.pool).toNat_lt
  have wi : Window s u 0 (dataPtr q.ins).toNat := Window.chunk c1 (.inl (by omega))
  have wf : Window u v 0 (dataPtr q.fees).toNat := Window.chunk c2 (.inl (by omega))
  have wp : Window v t 0 (dataPtr q.pool).toNat := Window.chunk c3 (.inl (by omega))
  have wi' : Window s u (q.fees.toNat+40) (2^64) := Window.chunk c1 (.inr (by omega))
  have wf' : Window u v (q.pool.toNat+40) (2^64) := Window.chunk c2 (.inr (by omega))
  have x := a.vault.shift lay.vault wi (Nat.zero_le _) (by omega) (by omega)
  have y := x.shift lay.vault wf (Nat.zero_le _) (by omega) (by omega)
  have i := (a.ins.write lay.ins c1).shift lay.ins wf (Nat.zero_le _) (by omega) (by omega)
  have f := a.fees.shift lay.fees wi' (by omega) (by omega) (by omega)
  have p := a.pool.shift lay.pool wi' (by omega) (by have := lay.pool.pad;omega) (by omega)
  have p' := p.shift lay.pool wf' (by omega) (by have := lay.pool.pad;omega) (by omega)
  exact ⟨y.shift lay.vault wp (Nat.zero_le _) (by omega) (by omega),
    i.shift lay.ins wp (Nat.zero_le _) (by omega) (by omega),
    (f.write lay.fees c2).shift lay.fees wp (Nat.zero_le _) (by omega) (by omega),
    p'.write lay.pool c3⟩

abbrev Apart (q : Slots) (j : Ptr) :=
  Outside q.g q.vault 165 j ∧ Outside q.g q.ins 92 j ∧ Outside q.g q.fees 69 j ∧
    Outside q.g q.pool 88 j

structure Written (s t : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) (k : Bumps) : Prop where
  records : Records t q rt b k
  debit : funds t q.g = b.g.funds.toNat - total rt b
  frame : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → Apart q j → t.mem j = s.mem j
  events : t.logs = s.logs

theorem preserved (paid : Paid s v i f t q rt b) :
    t.stackSp.toNat ≤ s.stackSp.toNat ∧ t.logs = s.logs ∧
    ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → Apart q j → t.mem j = s.mem j := by
  obtain ⟨u,a,tok⟩ := paid.vault
  have h0 := a.2.stack
  have h1 := tok.keep.stack
  have h2 := paid.ins.2.stack
  have h3 := paid.fees.2.stack
  have h4 := paid.pool.2.stack
  refine ⟨by omega,by rw [paid.pool.2.logs,paid.fees.2.logs,paid.ins.2.logs,tok.keep.logs,a.2.logs],?_⟩
  rintro j lo ⟨v,i,f,p⟩
  rw [paid.pool.2.keep j (by omega) p,paid.fees.2.keep j (by omega) f,
    paid.ins.2.keep j (by omega) i,tok.keep.keep j (by omega) v,a.2.keep j lo v]

theorem written (h : Ready s q rt b) (eff : Effect s w q rt b k) :
    Written s w q rt b k := by
  obtain ⟨v,i,f,t,u,_,paid,fr,save⟩ := eff.steps
  have lay := h.layout
  have a := MarketReservesAccount.allocations lay h.images paid
  have low := MarketReservesAccount.stack h.images paid
  have rows := records (MarketReservesFinish.later a low lay fr) lay save
  obtain ⟨stack,logs,keep⟩ := preserved paid
  obtain ⟨x,y,c1,c2,c3⟩ := save.writes
  have gl := lay.low
  have coin := lay.coin
  have gv := lay.gv
  have vi := lay.vi
  have io := lay.ins.data
  have fi := lay.ifee
  have fo := lay.fees.data
  have fp := lay.fp
  have po := lay.pool.data
  have io' := lay.ins.owner
  have fo' := lay.fees.owner
  have po' := lay.pool.owner
  have wd : Window t w ACC_MEM_LO.toNat (dataPtr q.ins).toNat :=
    (Window.stack fr low).join ((Window.chunk c1 (.inl (by omega))).join
      ((Window.chunk c2 (.inl (by omega))).join (Window.chunk c3 (.inl (by omega)))))
  refine ⟨rows,?_,?_,?_⟩
  · have balance := paid.debit.trans (congrArg (fun x => x-total rt b) (MarketReservesService.balance h))
    exact (congrArg UInt64.toNat (wd.word (p:=q.g+ABI.accLamportsOffset) (by omega)
      (by omega) (Nat.le_of_lt (UInt64.toNat_lt _)))).trans balance
  · intro j high out
    have away : ¬inSpanNat (ownerPtr q.ins) (48+92) j ∧
        ¬inSpanNat (ownerPtr q.fees) (48+69) j ∧ ¬inSpanNat (ownerPtr q.pool) (48+88) j :=
      ⟨out.2.1.2,out.2.2.1.2,out.2.2.2.2⟩
    unfold inSpanNat at away
    rw [c3.frame _ (by unfold inSpanNat;omega),c2.frame _ (by unfold inSpanNat;omega),
      c1.frame _ (by unfold inSpanNat;omega),fr.keep _ (by omega),keep j high out]
  · have trace := c3.write.quiet.trans (c2.write.quiet.trans (c1.write.quiet.trans fr.trace))
    exact (congrArg (fun tr => tr.2.2.1) trace).trans logs

end Program.MarketReservesStored
