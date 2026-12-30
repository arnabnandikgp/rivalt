import StartService

namespace Program.StartStored
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open StartRule (selected cost created)
open AccountView (dataPtr ownerPtr)
open BankSetupMap (Outside)
open StartSpace (Layout)
open StartEffect (Effect)
open CreateBank (funds)
variable {s t u : SvmState} {x m y p pid ix : Ptr} {a b : Row} {rt : StartRule.Runtime}
    {msg : Bytes} {bump : UInt8} {v : SvmState}

structure Written (s t : SvmState) (x m y : Ptr) (rt : StartRule.Runtime)
    (msg : Bytes) (a b : Row) (bump : UInt8) : Prop where
  debit : funds t x = a.funds.toNat - cost rt
  credit : funds t y = cost rt
  conserved : funds t x + funds t y = a.funds.toNat
  owner : BytesAt t (ownerPtr y) (Governance.asBytes rt.env.program)
  size : t.readU64 (y+ABI.accDataLenOffset) = 390
  payload : BytesAt t (dataPtr y) (created b.raw msg bump)
  margin : BytesAt t (dataPtr m) b.raw.data
  frame : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → Outside x y 390 j → t.mem j = s.mem j
  events : t.logs = s.logs

theorem written (place : Layout x m y ix b) (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (margin : BytesAt s (dataPtr m) b.raw.data) (enough : cost rt ≤ a.funds.toNat)
    (effect : Effect s t x y pid rt msg a b bump) :
    Written s t x m y rt msg a b bump := by
  obtain ⟨u,call,alloc,v,frame,save⟩ := effect.steps
  obtain ⟨floor,coin,left,key,data,right,owner,balance,size,target,last⟩ := place
  have limit := ix.toNat_lt
  have stack := call.stack
  have keep (j : Ptr) (high : s.stackSp.toNat ≤ j.toNat)
      (away : ¬ inSpanNat (dataPtr y) 390 j) : t.mem j = u.mem j := by
    rw [save.write.frame j (by rw [save.len];exact away),frame.keep _ (by omega)]
  have word (p : Ptr) (hi : s.stackSp.toNat ≤ p.toNat)
      (before : p.toNat+8 ≤ (dataPtr y).toNat) : t.readU64 p = u.readU64 p := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro j ge lt
    exact keep j (by omega) (by unfold inSpanNat;omega)
  have payer : funds t x = a.funds.toNat - cost rt := by
    rw [funds,word _ (by omega) (by omega)]
    exact alloc.debit
  have dst : funds t y = cost rt := by
    rw [funds,word _ (by omega) (by omega)]
    exact alloc.credit
  refine ⟨payer,dst,by rw [payer,dst];omega,BankFundMeta.keep alloc.owner.bytes ?_,
    (word _ (by omega) (by omega)).trans alloc.length,save.write.data,
    BankFundMeta.keep margin ?_,?_,?_⟩
  · rw [Governance.asBytes,width]
    intro j l r
    exact keep _ (by omega) (by unfold inSpanNat;omega)
  · intro j l r
    rw [keep _ (by omega) (by unfold inSpanNat;omega)]
    apply call.keep _ (by omega)
    unfold Outside inSpanNat
    constructor <;> omega
  · intro j high away
    have outside := away.2
    change ¬ inSpanNat (ownerPtr y) (48+390) j at outside
    rw [keep j high (by unfold inSpanNat at *;omega),call.keep j high away]
  · exact (congrArg (fun tr => tr.2.2.1) (save.write.quiet.trans frame.trace)).trans call.logs

theorem vacant (sel : selected msg) (bump : UInt8) (b : Row) :
    (created b.raw msg bump).drop 50 = List.replicate 340 0 := by
  have width : (Governance.asBytes b.raw.account.key).length = 32 := Wire.width ..
  have length : ((msg.drop 8).take 8).length = 8 := by
    have := sel.1
    rw [List.length_take,List.length_drop];omega
  let initial : Bytes := [125,151,65,43,90,207,190,104,7,bump] ++
    Governance.asBytes b.raw.account.key ++ (msg.drop 8).take 8
  have size : initial.length = 50 := by
    unfold initial
    rw [List.length_append,List.length_append,width,length]
    rfl
  change (initial ++ List.replicate 340 (0 : UInt8)).drop 50 = _
  rw [← size,List.drop_left]

end Program.StartStored
