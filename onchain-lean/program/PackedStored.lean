import PackedService

namespace Program.PackedStored
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedPlan (number cost created)
open Governance (asBytes)
open AccountView (dataPtr ownerPtr)
open BankSetupMap (Outside)
open PackedSpace (Layout)
open PackedEffect (Effect)
open CreateBank (funds)
variable {s t u v : SvmState} {x m pos y z p pid ix : Ptr} {a b c : Row} {msg : Bytes}
    {bump : UInt8} {rt : StartRule.Runtime} {tail : List Row} {r : Ptr} {j : Nat}

structure Written (s t : SvmState) (x m pos y : Ptr) (rt : StartRule.Runtime)
    (msg : Bytes) (a b c : Row) (bump : UInt8) : Prop where
  debit : funds t x = a.funds.toNat - cost rt
  credit : funds t y = cost rt
  conserved : funds t x + funds t y = a.funds.toNat
  owner : BytesAt t (ownerPtr y) (Governance.asBytes rt.env.program)
  size : t.readU64 (y+ABI.accDataLenOffset) = 6349
  payload : BytesAt t (dataPtr y) (created a b c msg bump)
  margin : BytesAt t (dataPtr m) b.raw.data
  position : BytesAt t (dataPtr pos) c.raw.data
  frame : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → Outside x y 6349 j → t.mem j = s.mem j
  events : t.logs = s.logs

theorem written (place : Layout x m pos y z ix b c) (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (margin : BytesAt s (dataPtr m) b.raw.data) (enough : cost rt ≤ a.funds.toNat)
    (position : BytesAt s (dataPtr pos) c.raw.data)
    (effect : Effect s t x y pid rt msg a b c tail bump) :
    Written s t x m pos y rt msg a b c bump := by
  obtain ⟨u,call,alloc,v,frame,save⟩ := effect.steps
  obtain ⟨⟨floor,coin,left,key,data,right,owner,balance,size,target,last⟩,_,mid,_,posData,posEnd,_,_⟩ := place
  have limit := ix.toNat_lt
  have stack := call.stack
  have keep (j : Ptr) (high : s.stackSp.toNat ≤ j.toNat)
      (away : ¬ inSpanNat (dataPtr y) 6349 j) : t.mem j = u.mem j := by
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
    BankFundMeta.keep margin ?_,BankFundMeta.keep position ?_,?_,?_⟩
  · rw [Governance.asBytes,width]
    intro j l r
    exact keep _ (by omega) (by unfold inSpanNat;omega)
  · intro j l r
    rw [keep _ (by omega) (by unfold inSpanNat;omega)]
    apply call.keep _ (by omega)
    unfold Outside inSpanNat
    constructor <;> omega
  · intro j l r
    rw [keep _ (by omega) (by unfold inSpanNat;omega)]
    apply call.keep _ (by omega)
    unfold Outside inSpanNat
    constructor <;> omega
  · intro j high away
    have outside := away.2
    change ¬ inSpanNat (ownerPtr y) (48+6349) j at outside
    rw [keep j high (by unfold inSpanNat at *;omega),call.keep j high away]
  · exact (congrArg (fun tr => tr.2.2.1) (save.write.quiet.trans frame.trace)).trans call.logs


theorem vacant (a b c : Row) (msg : Bytes) (bump : UInt8) :
    (created a b c msg bump).drop 107 = List.replicate 6242 0 := by
  let initial : Bytes := [110,16,26,69,189,219,27,203,1,bump] ++ asBytes b.raw.account.key ++
    asBytes c.raw.account.key ++ asBytes a.raw.account.key ++ [number msg]
  have size : initial.length = 107 := by
    simp only [initial,List.length_append,Governance.asBytes,width]
    rfl
  change (initial ++ List.replicate 6242 (0 : UInt8)).drop 107 = _
  rw [← size,List.drop_left]

end Program.PackedStored
