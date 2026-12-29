import OwnerMove

namespace Program.OwnerSend
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerEntry OwnerTriple OwnerErrors OwnerEvents
open OwnerThree (InputView Checked other second)
open OwnerPair (message program)
open OwnerAdmission (acc signer)
open OwnerMove (amount Layout headers)

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec)
    (r : Runtime) (o a c : Raw) (data : Bytes) (width : Ptr) (raw : Bytes) : Prop
    extends InputView s i xs r o a c width raw where
  prefixEq : raw.take 16 = data
  enough : 16 ≤ width
  tag : data.take 8 = [165,37,22,127,153,115,111,40]
  size : c.data.length = 1698
  room : 208 ≤ s.stackSp.toNat
  key : Address.Stored s (AccountView.keyPtr (signer i xs)) o.account.key
  address : ∀ t, Checked s t i xs width →
    r.derive (OwnerAdmission.parentSeed o c) (byte c 9) =
      Address.margin t (signer i xs) (other i xs) (program i xs width)

theorem countBytes {s : SvmState} {i width : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data raw : Bytes}
    (link : Linked s i xs r o a c data width raw) : data.length = 16 := by
  rw [← link.prefixEq,List.length_take,link.length]
  exact Nat.min_eq_left (UInt64.le_iff_toNat_le.mp link.enough)

theorem image {s t : SvmState} {i width : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data raw : Bytes}
    (link : Linked s i xs r o a c data width raw) (bytes : OwnerImage.BytesAt t (message i xs) raw) :
    OwnerImage.BytesAt t (message i xs) data := by
  rw [← link.prefixEq]
  refine ⟨by have := bytes.fits;rw [List.length_take];omega,?_⟩
  intro j hj
  rw [List.getElem_take]
  exact bytes.data j (by rw [List.length_take] at hj;omega)

def Initialized (r : Runtime) (o a c : Raw) :=
  OwnerMargin.Initialized r o a ∧ OwnerMargin.Initialized r o c

theorem view {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data raw : Bytes} {width : Ptr} {t : SvmState}
    (link : Linked s i xs r o a c data width raw) (addr : Checked s t i xs width) :
    OwnerMargin.View t (signer i xs) (other i xs) (program i xs width) r o c := by
  have x := OwnerThree.after link.toInputView addr
  have sp := x.ready.level
  have room := link.room
  have bound : s.stackSp.toNat ≤ (parent i xs).toNat := link.first.aboveM
  have := link.apart
  exact ⟨link.size,x.child,by omega,by change _ ≤ (second i xs).toNat;omega,x.writable,x.id,
    (OwnerAdmission.storedAfter link.key x.ready.above (by omega)).bytes.data,
    x.info,link.address t addr⟩

def check (ma ip : Ptr) : SolanaM Unit := do
  requireKeyNe (AccountView.keyPtr ma) (AccountView.keyPtr ip) 6008
  requireKeyEq (AccountView.dataPtr ma+10) (AccountView.dataPtr ip+10) 6008

def call (i width : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  Owner.requireMargin (signer i xs) (acc i xs) (program i xs width) 6005
  Owner.requireMargin (signer i xs) (other i xs) (program i xs width) 6008
  check (acc i xs) (other i xs)
  SolanaM.require (width >= 16) Err.invalidInstructionData
  Owner.clear (parent i xs)
  let n ← loadU64 (message i xs) 8
  OwnerFlow.run (acc i xs) (other i xs) n true true

theorem route {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data raw : Bytes} {width : Ptr}
    (link : Linked s i xs r o a c data width raw) (signed : o.signer = true) :
    Owner.entry i s = call i width xs s := by
  have length : data.length = 16 := countBytes link
  have tag : s.readU64 (message i xs) = 0x286f73997f1625a5 :=
    (AccountImage.tagEq (image link link.ix) (by omega) _).mpr link.tag
  have short : 8 ≤ width := UInt64.le_trans (by decide) link.enough
  rw [OwnerRoutes.entry link.serialized link.count link.owner (link.signed.mpr signed) short,tag]
  simp only [OwnerRoutes.select,beq_self_eq_true,ite_true,Bind.bind,SolanaM.bind]
  have eq : OwnerRoutes.send (accPtr i xs 0) (accPtr i xs 1) (accPtr i xs 2)
      (afterAccsPtr i xs+8) (afterAccsPtr i xs+8+width) width = call i width xs := by
    simp only [call,check,OwnerRoutes.send,Owner.transferCheck,GovernRole.assoc]
    rfl
  rw [eq]
  cases call i width xs s <;> rfl

theorem fromProgram {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data raw : Bytes} {width : Ptr} {post : SvmState}
    (link : Linked s i xs r o a c data width raw) (ok : Owner.entry i s = .ok () post) :
    Initialized r o a c := by
  have signed := link.signed.mp (ownerSigned link.serialized link.count _ ok).2
  rw [route link signed,call,bind_ok_iff] at ok
  obtain ⟨⟨⟩,t,first,rest⟩ := ok
  obtain ⟨⟨⟩,_,last,_⟩ := (bind_ok_iff ..).mp rest
  exact ⟨OwnerMargin.initialized link.first signed first,
    OwnerMargin.initialized (view link ((marginCheck ..).mp first).2.1) signed last⟩

def compatible (a c : Raw) : Bool :=
  a.account.key != c.account.key && key a 10 == key c 10

theorem checkStep {s : SvmState} {ma ip : Ptr} {a c : Raw}
    (first : Address.Stored s (AccountView.keyPtr ma) a.account.key)
    (last : Address.Stored s (AccountView.keyPtr ip) c.account.key)
    (m : OwnerImage.BytesAt s (AccountView.dataPtr ma) a.data)
    (p : OwnerImage.BytesAt s (AccountView.dataPtr ip) c.data)
    (ms : a.data.length = 1698) (cs : c.data.length = 1698) :
    check ma ip s = if compatible a c then .ok () s else .err 6008 s := by
  have test (x y : Ptr) (v w : Key) (h : AccountImage.KeyAt s x v) (k : AccountImage.KeyAt s y w) :
      pubkeyEq x y s = .ok (v == w) s := by
    apply (pubkeyEq_ok_iff ..).mpr
    refine ⟨?_,rfl⟩
    apply Bool.eq_iff_iff.mpr
    rw [beq_iff_eq,decide_eq_true_eq,AccountImage.keyEq h k]
  have same := test _ _ _ _ first.bytes.data last.bytes.data
  have domain : pubkeyEq (AccountView.dataPtr ma+10) (AccountView.dataPtr ip+10) s =
      .ok (key a 10 == key c 10) s := test _ _ _ _ (AccountImage.asKey m 10 (by omega))
        (AccountImage.asKey p 10 (by omega))
  simp only [check,requireKeyNe,requireKeyEq,Bind.bind,SolanaM.bind,same,SolanaM.require,compatible,bne]
  by_cases sameKey : a.account.key = c.account.key
  · simp [sameKey,SolanaM.fail]
  by_cases sameDomain : key a 10 = key c 10 <;>
    simp [sameKey,domain,sameDomain,SolanaM.pure,SolanaM.fail]

structure Ready (s u : SvmState) (i : Ptr) (xs : List SerializedAccSpec)
    (a c : Raw) (data : Bytes) : Prop where
  images : OwnerDual.Both u u (parent i xs) (second i xs) a.data c.data
  ix : OwnerImage.BytesAt u (message i xs) data
  keep : ∀ x : Ptr, s.stackSp.toNat ≤ x.toNat → u.mem x = s.mem x
  trace : traceOf u = traceOf s
  level : u.stackSp.toNat + 208 = s.stackSp.toNat

theorem execute {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data raw : Bytes} {width : Ptr}
    (link : Linked s i xs r o a c data width raw) (init : Initialized r o a c) :
    ∃ t u, Ready s u i xs a c data ∧ traceOf t = traceOf s ∧
      Owner.entry i s =
        if Venue.Owner.margin r o a then
          if Venue.Owner.margin r o c && compatible a c then
            if Venue.Owner.clear a then
              OwnerFlow.run (acc i xs) (other i xs) (amount data) true true u
            else .err 6012 u
          else .err 6008 u
        else .err 6005 t := by
  obtain ⟨t,one,addr,ma⟩ := OwnerMargin.prepared link.first init.1 6005
  obtain ⟨u,two,_,ip⟩ := OwnerMargin.prepared (view link addr) init.2 6008
  have x := OwnerThree.after link.toInputView addr
  have sp := one.level
  have sp' := two.level
  have le : u.stackSp.toNat ≤ t.stackSp.toNat := by omega
  have above : s.stackSp.toNat ≤ (parent i xs).toNat := link.first.aboveM
  have sep := link.apart
  have tail := link.endData
  have ms := link.first.size
  have m := OwnerScratch.keepInput one.margin (by change _ ≤ (parent i xs).toNat; omega) two.above
  have ix := image link (OwnerScratch.keepInput x.ix (by omega) two.above)
  have key := checkStep (a := a) (c := c)
    (OwnerAdmission.storedAfter x.first.address two.above le)
    (OwnerAdmission.storedAfter x.info.address two.above le) m two.margin ms link.size
  have clear := OwnerProof.clearMarginOutcome (OwnerRead.margin m ms init.1.count)
  have n := OwnerMove.arg ix (by exact Nat.le_of_eq (countBytes link).symm)
  refine ⟨t,u,⟨OwnerDual.start m two.margin (by rw [ms];exact sep),ix,?_,
    two.trace.trans one.trace,by omega⟩,one.trace,?_⟩
  · intro z h
    exact (two.above.keep _ (by omega)).trans (one.above.keep _ h)
  rw [route link init.1.signed]
  simp only [call,Bind.bind,SolanaM.bind,ma]
  cases Venue.Owner.margin r o a
  · rfl
  simp only [ite_true,ip]
  cases Venue.Owner.margin r o c
  · rfl
  simp only [ite_true,key,Bool.true_and]
  cases compatible a c
  · rfl
  have decoded : ∀ v, SolanaM.require (width >= 16) Err.invalidInstructionData v = .ok () v := by
    intro v
    simp only [SolanaM.require,decide_eq_true link.enough,ite_true];rfl
  simp only [ite_true,decoded,parent,clear,loadU64,rawLoadU64]
  cases Venue.Owner.clear a
  · rfl
  simp only [ite_true,n]

theorem ne {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data raw : Bytes} {width : Ptr} (link : Linked s i xs r o a c data width raw) :
    data ≠ [116,223,191,72,63,82,23,90] := by
  intro h
  have len : data.length = 16 := countBytes link
  simp [h] at len

theorem trace {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data raw : Bytes} {width : Ptr} (link : Linked s i xs r o a c data width raw) (now : RiskWire.Clock) :
    OwnerFault.first (OwnerFault.checks r now data [o,a,c]) =
      if Venue.Owner.margin r o a then
        if Venue.Owner.margin r o c && compatible a c then
          if Venue.Owner.clear a then
            OwnerFault.first (OwnerFlow.limits a c true true (amount data))
          else some (.custom 6012)
        else some (.custom 6008)
      else some (.custom 6005) := by
  have len : data.length = 16 := countBytes link
  simp [OwnerFault.checks,link.tag,len,ne link,OwnerFault.send,OwnerFault.first,compatible,
    OwnerFlow.limits,OwnerFlow.src,OwnerFlow.dst,OwnerFlow.offset,amount,and_assoc]

theorem receipt {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data raw : Bytes} {width : Ptr} {now : RiskWire.Clock}
    (link : Linked s i xs r o a c data width raw) (layout : Layout s i xs now 208)
    (init : Initialized r o a c) :
    Matches s i xs r now o a c data (Owner.entry i s) := by
  obtain ⟨t,u,ready,silent,step⟩ := execute link init
  have diag := trace link now
  rw [step]
  cases mode : Venue.Owner.margin r o a
  · apply failure silent
    rw [diag,mode]; rfl
  rw [ite_eq_left rfl]
  cases active : (Venue.Owner.margin r o c && compatible a c)
  · apply failure ready.trace
    rw [diag,mode,active]; rfl
  rw [ite_eq_left rfl]
  cases clear : Venue.Owner.clear a
  · apply failure ready.trace
    rw [diag,mode,active,clear]; rfl
  rw [ite_eq_left rfl]
  have result := OwnerFlow.result (pair := true) (o := o) (headers link.toInputView layout)
    (by decide) ready.level ready.keep ready.trace ready.images link.first.size link.size
    init.1.owner (amount data) true
  cases run : OwnerFlow.run (acc i xs) (other i xs) (amount data) true true u with
  | err code v =>
    rw [run] at result
    apply failure result.2
    rw [diag,mode,active,clear]
    exact result.1.symm
  | ok val post =>
    cases val
    rw [run] at result
    obtain ⟨l,b,seq,g,pay,rev,gen,eff⟩ := result.2
    have share : Venue.Owner.shares r o a c = true := by
      simp only [compatible,Bool.and_eq_true] at active
      simp only [Venue.Owner.shares,mode,active.1,active.2.1,active.2.2,clear,Bool.and_self]
    have len : data.length = 16 := countBytes link
    apply success (ne link) _ eff
    simp only [OwnerFlow.src,OwnerFlow.dst,OwnerFlow.offset,ite_true,amount] at pay
    simp [Venue.Owner.dispatch,link.tag,len,share,Venue.Owner.internal,
      guard,pay,rev,gen rfl,OwnerPay.event,OwnerFlow.update,OwnerFlow.revise,OwnerFlow.kind,amount]

theorem fromActive {r : Runtime} {o a : Raw} (ok : OwnerContract.Active r o a) :
    OwnerMargin.Initialized r o a :=
  let ⟨sig,w,pr,_,tag,_,_,n,k,addr⟩ := ok
  ⟨sig,w,pr,tag,k,addr,n⟩

theorem decisions {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data raw : Bytes} {width : Ptr} {now : RiskWire.Clock}
    (link : Linked s i xs r o a c data width raw) (layout : Layout s i xs now 208) :
    Agrees s i xs r now o a c data := by
  apply OwnerTriple.decisions (P := Initialized r o a c)
    (fun _ ok => fromProgram link ok) _ (receipt link layout)
  intro z ok
  have spec := (OwnerContract.transfer_iff _ _ _ _ _ _ _ link.tag (countBytes link)).mp ok
  exact ⟨fromActive spec.1,fromActive spec.2.1⟩

end Program.OwnerSend
