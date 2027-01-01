import BudgetOpenEffect
import BudgetOpenFields

namespace Program.BudgetOpenStored
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (dataPtr keyPtr ownerPtr)
open Governance (asBytes)
open OwnerPair (program)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}

open BudgetOpenRule
variable {f : Fixed}

open BudgetOpenHeader (Slots)
variable {q : Slots}

open BankSetupMap (Outside)

open BudgetOpenRead (Parent Between)

variable {count : Ptr}

open BudgetOpenEffect (Effect Ready)

open CreateBank (funds)

structure Written (s t : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes)
    (f : Fixed) (bump : UInt8) : Prop where
  debit : funds t q.g = f.gov.funds.toNat - charge rt f
  credit : funds t q.y = charge rt f + f.budget.funds.toNat
  conserved : funds t q.g + funds t q.y = f.gov.funds.toNat + f.budget.funds.toNat
  owner : BytesAt t (ownerPtr q.y) (asBytes rt.env.program)
  size : t.readU64 (q.y+ABI.accDataLenOffset) = 76
  payload : BytesAt t (dataPtr q.y) (created f msg bump)
  fields : BudgetOpenFields.Fields (created f msg bump) msg f.market.raw.account.key bump
  config : BytesAt t (dataPtr q.c) f.cfg.raw.data
  market : BytesAt t (dataPtr q.m) f.market.raw.data
  source : AccountImage.KeyAt t (keyPtr q.m) f.market.raw.account.key
  frame : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → Outside q.g q.y 76 j → t.mem j = s.mem j
  events : t.logs = s.logs

theorem written (h : Ready s q env rt msg f) (enough : charge rt f ≤ f.gov.funds.toNat)
    (wide : 18 ≤ msg.length) (effect : Effect s t q rt msg f bump) : Written s t q rt msg f bump := by
  obtain ⟨u,v,call,alloc,frame,save⟩ := effect.steps
  have pars := (BudgetOpenStart.prepared h.images h.layout call)
  have low := h.images.low
  obtain ⟨floor,coin,cfg,market,owner,balance,size,target,last⟩ := h.layout
  have limit := q.ix.toNat_lt
  have stack := call.stack
  have keep (j : Ptr) (high : s.stackSp.toNat ≤ j.toNat)
      (away : ¬ inSpanNat (dataPtr q.y) 76 j) : t.mem j = u.mem j := by
    rw [save.frame j away,frame.keep _ (by omega)]
  have word (p : Ptr) (hi : s.stackSp.toNat ≤ p.toNat)
      (before : p.toNat+8 ≤ (dataPtr q.y).toNat) : t.readU64 p = u.readU64 p := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro j ge lt
    exact keep j (by omega) (by unfold inSpanNat;omega)
  have left := cfg.left
  have mid := cfg.mid
  have right := cfg.right
  have payer : funds t q.g = f.gov.funds.toNat - charge rt f := by
    rw [funds,word _ (by omega) (by omega)]
    exact alloc.debit.trans (Nat.add_sub_add_right ..)
  have dst : funds t q.y = charge rt f + f.budget.funds.toNat := by
    rw [funds,word _ (by omega) (by omega)]
    exact alloc.credit
  have retain (a : Ptr) (r : Row) (im : Parent v a r) (atPos : Between q.g a q.y r) :
      BytesAt t (dataPtr a) r.raw.data :=
    save.keep im.bytes (.inr (by have := atPos.right;omega))
  refine ⟨payer,dst,by rw [payer,dst];omega,BankFundMeta.keep alloc.owner.bytes ?_,
    (word _ (by omega) (by omega)).trans alloc.length,save.write.data,
    BudgetOpenFields.readback f wide bump,retain _ _ (pars.cfg.later frame) cfg,retain _ _ (pars.market.later frame) market,
    (save.keep (pars.market.later frame).key.bytes (.inr ?_)).data,?_,?_⟩
  · rw [asBytes,width]
    intro j l r
    exact keep _ (by omega) (by unfold inSpanNat;omega)
  · rw [width]
    obtain ⟨_,a,b⟩ := market
    omega
  · intro j high away
    have outside := away.2
    change ¬ inSpanNat (ownerPtr q.y) (48+76) j at outside
    rw [keep j high (by unfold inSpanNat at *;omega),call.keep j high away]
  · exact (congrArg (fun tr => tr.2.2.1) (save.write.quiet.trans frame.trace)).trans call.logs

end Program.BudgetOpenStored
