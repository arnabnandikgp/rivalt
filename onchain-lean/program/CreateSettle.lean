import CreateReceipt

namespace Program.CreateSettle
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateFresh CreateBank CreateProtocol CreateReceipt

/-! The final stores must leave both lamport words alone. Transaction
rent checks are separate from the instruction's successful return. -/

theorem unchanged {s t : SvmState} {p : Ptr} {xs : Bytes} (h : StoreImage.Updated s t p xs)
    (q : Ptr) (before : (q+ABI.accLamportsOffset).toNat+8 ≤ p.toNat) :
    funds t q = funds s q := by
  let a := q+ABI.accLamportsOffset
  have im : OwnerImage.BytesAt s a (encode 8 (s.readU64 a).toNat) := by
    have := p.toNat_lt
    refine ⟨?_,Output.word64 rfl⟩
    rw [width]
    unfold a
    omega
  have kept := CreateStore.preserved h im (.inr (by rw [width];exact before))
  have eq := (AccountImage.tagEq kept (by simp [width]) (s.readU64 a)).mpr
    (List.take_of_length_le (by simp [width]))
  exact congrArg UInt64.toNat eq

theorem balances {s t : SvmState} {g d pid : Ptr} {e : Env} {a out : Raw}
    (writes : Writes s t g d pid e a out)
    (payerWord : (g+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr d).toNat)
    (creditWord : (d+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr d).toNat)
    (paid : cost s 42 ≤ funds s g) :
    funds t g = funds s g - cost s 42 ∧ funds t d = cost s 42 ∧
    funds t g + funds t d = funds s g := by
  obtain ⟨w,alloc,updates⟩ := writes
  rw [unchanged updates g payerWord,unchanged updates d creditWord,alloc.debit,alloc.credit]
  exact ⟨rfl,rfl,Nat.sub_add_cancel paid⟩

abbrev op : Engine.Entry := ⟨ix,"initialize_protocol",.creation⟩

structure Profile (r : Rent.Schedule) (e : Env) (a p y : Raw) (cash system : Nat) : Prop where
  payer : a.account.program = 0
  ordinary : a.executable = false
  empty : a.data = []
  distinct : p.account.key ≠ a.account.key
  clearing : e.runtime.clearing ≠ 0
  spl : e.runtime.clearing ≠ e.runtime.token
  bounded : cash < 2^64
  systemFunds : system < 2^64
  initial : r.base ≤ cash
  price : 0 < Rent.minimum r 42
  fits : Rent.minimum r 42 < 2^64

def request (r : Rent.Schedule) (e : Env) (a p : Raw) : Rent.Step :=
  ⟨Rent.minimum r 42,⟨0,[a.account.key,p.account.key],
    encode 4 0 ++ encode 8 (Rent.minimum r 42) ++ encode 8 42 ++ asBytes e.runtime.clearing⟩⟩

theorem plan {r : Rent.Schedule} {e : Env} {a p y : Raw} {cash system : Nat}
    (profile : Profile r e a p y cash system) (ready : Ready a p y 0) :
    Rent.steps r e.runtime op [a,p,y] [cash,0,system] = some [request r e a p] := by
  obtain ⟨payer,writable,owner,_,empty,exe⟩ := ready
  simp [Creation.payer] at payer
  simp [Rent.steps,Rent.allocations,request,List.mapM_cons,payer.1.1.1,payer.1.1.2,
    profile.payer,profile.ordinary,profile.empty,profile.distinct,writable,owner,empty,exe,
    profile.price,profile.fits,guard]

theorem settled {r : Rent.Schedule} {e : Env} {a p y : Raw} {cash system : Nat}
    (profile : Profile r e a p y cash system) (ready : Ready a p y 0) (b : UInt8)
    (paid : Rent.minimum r 42 ≤ cash) :
    Rent.settle r e.runtime [a,p,y] [a,initialized e a p b,y] [cash,0,system] =
      some ([cash - Rent.minimum r 42,Rent.minimum r 42,system],[(request r e a p).call]) := by
  obtain ⟨payer,writable,owner,_,empty,exe⟩ := ready
  simp [Creation.payer] at payer
  have size : (initialized e a p b).data.length = 42 := by
    simp [initialized,CreateStore.protocolBytes,asBytes,width]
  have initKey : (initialized e a p b).account.key = p.account.key := rfl
  have prog : (initialized e a p b).account.program = e.runtime.clearing := rfl
  simp [Rent.settle,Rent.collect,Rent.charge,Rent.create,request,guard,initKey,prog,size,
    show (0#256) ≠ e.runtime.clearing from profile.clearing.symm,profile.spl,profile.bounded,profile.systemFunds,profile.distinct,
    profile.price,profile.fits,paid,owner,writable,exe,empty,profile.payer,profile.empty,
    profile.ordinary,payer.1.1.1,payer.1.1.2]

def report (a out y : Raw) : Engine.Report := ⟨true,[a,out,y],[],none⟩

def refused (r : Rent.Schedule) (e : Env) (a p y : Raw) (cash system : Nat) : Rent.Result :=
  ⟨Engine.stop [a,p,y],[cash,0,system],[],[(request r e a p).call]⟩

def confirmed (r : Rent.Schedule) (e : Env) (a p y out : Raw) (cash system : Nat) : Rent.Result :=
  let call := (request r e a p).call
  ⟨report a out y,[cash - Rent.minimum r 42,Rent.minimum r 42,system],[call],[call]⟩

theorem result {r : Rent.Schedule} {e : Env} {a p y out : Raw} {cash system : Nat}
    (profile : Profile r e a p y cash system)
    (ok : Creation.dispatch e ix [a,p,y] = some [a,out,y]) :
    Rent.finalize r e.runtime [a,p,y] [cash,0,system] [request r e a p] (report a out y) =
      some (if cash = Rent.minimum r 42 ∨ Rent.minimum r 42 + r.base ≤ cash then
        confirmed r e a p y out cash system else refused r e a p y cash system) := by
  obtain ⟨ready,_,b,_,rfl⟩ := (host ..).mp ok
  have pos := profile.price
  split
  · next good =>
    have le : Rent.minimum r 42 ≤ cash := by omega
    have dust : Rent.leavesDust r cash [request r e a p] = false := by
      simp [Rent.leavesDust,request];omega
    have paid : Rent.attempt cash [request r e a p] = (true,[(request r e a p).call]) := by
      simp [Rent.attempt,request,Nat.not_lt.mpr le]
    rw [Rent.finalize]
    simp [guard,paid,dust,report,settled profile ready b le,confirmed,
      show (request r e a p).cost = Rent.minimum r 42 by rfl]
  · next bad =>
    have refuse : cash < ([request r e a p].map Rent.Step.cost).sum ∨
        Rent.leavesDust r cash [request r e a p] = true := by
      simp [Rent.leavesDust,request]
      omega
    rw [Rent.rollback _ _ _ _ _ _ _ (refuse.imp_right Or.inr)]
    simp [Rent.attempt,refused]
    split <;> rfl

theorem final {s post : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {a p y : Raw} {systemFunds : Nat}
    (link : CreateReceipt.Input s i xs e a p y)
    (profile : Profile (CreateRent.schedule s.rent) e a p y (funds s (payer i xs)) systemFunds)
    (payerWord : (payer i xs+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr (dst i xs)).toNat)
    (creditWord : (dst i xs+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr (dst i xs)).toNat)
    (ok : Create.entry i s = .ok () post) :
    let r := CreateRent.schedule s.rent
    let cash := funds s (payer i xs)
    let fundsIn := [cash,0,systemFunds]
    let step := request r e a p
    funds post (payer i xs) + funds post (dst i xs) = cash ∧
    funds post (dst i xs) = Rent.minimum r 42 ∧
    Rent.steps r e.runtime op [a,p,y] fundsIn = some [step] ∧
    ∃ out, Creation.dispatch e ix [a,p,y] = some [a,out,y] ∧
      Rent.finalize r e.runtime [a,p,y] fundsIn [step] (report a out y) =
        some (if funds post (payer i xs) = 0 ∨ r.base ≤ funds post (payer i xs) then
          confirmed r e a p y out cash systemFunds else refused r e a p y cash systemFunds) := by
  have h := receipt link
  rw [ok] at h
  obtain ⟨paid,out,dispatch,writes⟩ := h
  obtain ⟨debit,credit,total⟩ := balances writes payerWord creditWord paid
  have ready := ((host ..).mp dispatch).1
  refine ⟨total,credit,plan profile ready,out,dispatch,?_⟩
  rw [result profile dispatch,debit]
  change Rent.minimum (CreateRent.schedule s.rent) 42 ≤ funds s (payer i xs) at paid
  change funds post (payer i xs) = funds s (payer i xs) -
    Rent.minimum (CreateRent.schedule s.rent) 42 at debit
  unfold cost
  simp only [show (42:Ptr).toNat = 42 by rfl]
  split <;> split <;> first | rfl | omega

theorem denied {s : SvmState} {ptr : Ptr} {k : Key}
    (key : AccountImage.KeyAt s ptr k) (foreign : k ≠ Creation.localGov) :
    Create.localKey ptr s = .err 6001 s := by
  have no : Create.localKey ptr s ≠ .ok () s :=
    fun h => foreign ((CreateFresh.governance key).mp h).1
  simp only [Create.localKey,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,SolanaM.require] at no ⊢
  split
  · rename_i h
    rw [ite_eq_left h] at no
    exact False.elim (no rfl)
  · rfl

theorem late {s : SvmState} {g d sys pid : Ptr} {e : Env} {a p y : Raw} {b : UInt8}
    (m : Mapping s g d sys pid e a p y) (ready : Ready a p y 0)
    (lookup : e.derive [Creation.seed "cfg"] = some (p.account.key,b))
    (paid : cost s 42 ≤ funds s g) (foreign : a.account.key ≠ Creation.localGov) :
    ∃ w, Create.protocol g d sys pid s = .err 6001 w ∧
      Allocated w g d pid 42 a.account.key e.runtime.clearing (funds s g) (cost s 42) ∧
      OwnerReceipt.visible s (Create.protocol g d sys pid s) = s := by
  obtain ⟨t,find⟩ := existsFound m b lookup
  obtain ⟨_,u,call,rfl⟩ := (found m b t).mp find
  have bank := m.system ready b lookup u call
  have price : cost (after s u) 42 = cost s 42 := by unfold cost;rw [m.schedule u call]
  obtain ⟨w,invoke⟩ := (funded bank).mpr (by rw [price];exact paid)
  have alloc := (created bank invoke).2
  rw [price] at alloc
  have reject := denied (s := w) (ptr := AccountView.keyPtr g) alloc.signer.bytes.data foreign
  have first := (fresh m.input (t := s)).mpr ⟨ready,rfl⟩
  have setupOk : setup d pid s = .ok (buf s,b) (after s u) := by
    rw [setupStep,bind_ok_iff]
    exact ⟨_,_,find,rfl⟩
  have full : Create.protocol g d sys pid s = .err 6001 w := by
    simp only [parts,Bind.bind,SolanaM.bind,first,setupOk,tail,invoke,reject]
  exact ⟨w,full,alloc,by rw [full];rfl⟩

end Program.CreateSettle
