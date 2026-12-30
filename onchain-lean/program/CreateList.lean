import CreateListBank

namespace Program.CreateList
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateFresh CreateBank CreateSingle CreateListHost CreateListBank

/-! Expose the exact ordering in the six-account listing route. -/

def setup (m pid msg : Ptr) : SolanaM (Ptr × UInt8) := do
  let seeds ← stackAlloc 160
  storeU64 seeds 145 0x74656b72616d
  Owner.seed seeds 0 (seeds+145) 6
  Owner.seed seeds 16 (msg+8) 4
  let b ← Create.find m pid seeds 2
  return (seeds,b)

theorem setupStep (s : SvmState) (m pid msg : Ptr) :
    setup m pid msg s = (Create.find m pid (buf s) 2 >>= fun b => pure (buf s,b)) (args s msg) := by
  have alloc : stackAlloc 160 s = .ok (buf s) {s with stackSp := buf s} := rfl
  simp only [setup,Bind.bind,SolanaM.bind,alloc,Owner.seed,storeU64,rawStoreU64,args,OwnerScratch.pair]

def complete (d m st msg : Ptr) (mb sb : UInt8) : SolanaM Unit := do
  CreateListGate.update (AccountView.dataPtr d) msg
  CreateListStore.saveMarket m (AccountView.keyPtr d) (msg+8) mb
  CreateListStore.saveState st (AccountView.keyPtr m) sb

def second (g d m st sys pid msg seeds : Ptr) (mb : UInt8) : SolanaM Unit := do
  storeU64 seeds 145 0x65746174736d
  let sb ← Create.find st pid seeds 2
  Create.invoke g st sys pid 51 seeds
  complete d m st msg mb sb

theorem parts (g d m st sys pid msg : Ptr) :
    Create.listing g d m st sys pid msg = (do
      requireWritable d
      Create.fresh g m sys
      Create.fresh g st sys
      let bs ← setup m pid msg
      Create.invoke g m sys pid 83 bs.1
      second g d m st sys pid msg bs.1 bs.2 : SolanaM Unit) := by
  simp only [setup,second,complete,CreateListGate.update,CreateListStore.saveMarket,
    CreateListStore.saveState,GovernRole.assoc,CreateInvoke.pureBind]
  rfl

variable {t v : SvmState} {g m st sys pid msg : Ptr} {e : Env}
    {o a r y : Raw} {id : UInt32} {mb : UInt8}

theorem following (h : Context t g m st sys pid msg e o a r y id)
    (one : First t v g m sys pid msg mb) (d : Ptr) (post : SvmState) :
    second g d m st sys pid msg (buf t) mb v = .ok () post ∧ Ready o r y 0 ↔
      ∃ sb w, Second t v w g st sys pid sb ∧ complete d m st msg mb sb w = .ok () post := by
  have head : storeU64 (buf t) 145 0x65746174736d v = .ok () (swap t v) := rfl
  rw [second,bind_ok_iff,OwnerContext.one]
  simp only [head,SvmStep.ok.injEq,true_and,bind_ok_iff,OwnerContext.one,
    Second,Opened,fresh (h.state v mb one).input]
  constructor
  · rintro ⟨⟨_,rfl,b,z,ok,w,call,last⟩,ready⟩
    exact ⟨b,w,⟨⟨ready,trivial⟩,z,ok,call⟩,last⟩
  · rintro ⟨b,w,⟨⟨ready,_⟩,z,ok,call⟩,last⟩
    exact ⟨⟨_,rfl,b,z,ok,w,call,last⟩,ready⟩

theorem run (h : Context t g m st sys pid msg e o a r y id) {d : Ptr} {dom : Raw}
    (writable : t.readU8 (d+ABI.accIsWritableOffset) ≠ 0 ↔ dom.account.writable = true)
    (post : SvmState) :
    Create.listing g d m st sys pid msg t = .ok () post ↔
    dom.account.writable ∧ ∃ mb v sb w, First t v g m sys pid msg mb ∧
      Second t v w g st sys pid sb ∧ complete d m st msg mb sb w = .ok () post := by
  rw [parts,bind_ok_iff,OwnerContext.one]
  conv =>
    lhs
    simp only [requireWritable_ok_iff,writable,and_assoc,exists_and_left,exists_eq_left]
    simp only [bind_ok_iff,OwnerContext.one]
    simp only [fresh h.market.input,and_assoc,exists_and_left,exists_eq_left]
    simp only [fresh h.pre,and_assoc,exists_and_left,exists_eq_left]
    simp only [bind_ok_iff,setupStep,pure_ok_iff]
  constructor
  · rintro ⟨wr,ready,pre,_,u,⟨b,z,ok,rfl,rfl⟩,v,call,last⟩
    have one : First t v g m sys pid msg b :=
      ⟨(fresh h.market.input).mpr ⟨ready,rfl⟩,u,ok,call⟩
    obtain ⟨sb,w,two,step⟩ := (following h one d post).mp ⟨last,pre⟩
    exact ⟨wr,b,v,sb,w,one,two,step⟩
  · rintro ⟨wr,b,v,sb,w,one,two,step⟩
    obtain ⟨last,pre⟩ := (following h one d post).mpr ⟨sb,w,two,step⟩
    obtain ⟨first,z,ok,call⟩ := one
    exact ⟨wr,((fresh h.market.input).mp first).1,pre,_,_,⟨b,z,ok,rfl,rfl⟩,v,call,last⟩

abbrev payer (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 0
abbrev cfg (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 1
abbrev domainPtr (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 2
abbrev marketPtr (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 3
abbrev statePtr (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 4
abbrev system (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 5
abbrev program (i : Ptr) (xs : List SerializedAccSpec) := OwnerPair.program i xs 13
abbrev message := OwnerPair.message
abbrev root (i : Ptr) (xs : List SerializedAccSpec) := GovernRoute.root i xs 13
abbrev issue (i : Ptr) (xs : List SerializedAccSpec) :=
  Create.listing (payer i xs) (domainPtr i xs) (marketPtr i xs) (statePtr i xs) (system i xs)
    (program i xs) (message i xs)

theorem route {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s i xs 13) (count : xs.length = 6)
    (head : s.readU64 (message i xs) = 0x204371be35035da1) :
    Create.entry i s = (root i xs >>= fun _ => issue i xs) s := by
  have num : Input.numAccounts i s = .ok 6 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,count]
    rfl
  have parse := hv.parse6_valid (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  unfold message OwnerPair.message at head
  simp only [Create.entry,Bind.bind,SolanaM.bind,num,parse,
    show ((6:UInt64) == 9) = false by decide,show ((6:UInt64) == 3) = false by decide,
    show ((6:UInt64) == 4) = false by decide,
    Bool.false_eq_true,ite_false,beq_self_eq_true,ite_true,ok,loadU64,rawLoadU64,UInt64.add_zero,head]
  unfold root GovernRoute.root issue payer domainPtr marketPtr statePtr system program message
    OwnerPair.program OwnerPair.message
  cases Govern.authority (accPtr i xs 0) (accPtr i xs 1) (accPtr i xs 2) (afterAccsPtr i xs+8+13) s with
  | err => rfl
  | ok _ t =>
    simp only
    cases Create.listing (accPtr i xs 0) (accPtr i xs 2) (accPtr i xs 3) (accPtr i xs 4)
      (accPtr i xs 5) (afterAccsPtr i xs+8+13) (afterAccsPtr i xs+8) t <;> rfl

end Program.CreateList
