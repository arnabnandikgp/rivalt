import CreateProtocol

namespace Program.CreateReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateFresh CreateBank CreateProtocol AccountImage

/-! The input is a serialized three-account request for fresh protocol
creation. Address table agreement and the classic System program contract
are external premises. Authorization and solvency are conclusions. -/

structure Mapping (s : SvmState) (g d sys pid : Ptr) (e : Env) (a p y : Raw) : Prop where
  input : Linked s g d sys a p y 0
  space : 160 ≤ s.stackSp.toNat
  separate : (AccountView.keyPtr g).toNat + 32 ≤ (AccountView.dataPtr d).toNat
  derives : e.derive [Creation.seed "cfg"] = CreateFind.result (buf s) (search s pid)
  image : ∀ u, search s pid = .ok 0 u → KeyAt u (AccountView.keyPtr d) p.account.key
  schedule : ∀ u, search s pid = .ok 0 u → (after s u).rent = s.rent
  system : Ready a p y 0 → ∀ b, e.derive [Creation.seed "cfg"] = some (p.account.key,b) →
    ∀ u, search s pid = .ok 0 u →
    Bank (after s u) g d sys pid 42 (buf s) a.account.key e.runtime.clearing (funds s g)

theorem found {s : SvmState} {g d sys pid : Ptr} {e : Env} {a p y : Raw}
    (m : Mapping s g d sys pid e a p y) (b : UInt8) (t : SvmState) :
    Create.find d pid (buf s) 1 (args s) = .ok b t ↔
      e.derive [Creation.seed "cfg"] = some (p.account.key,b) ∧
      ∃ u, search s pid = .ok 0 u ∧ t = after s u := by
  have room : (buf s).toNat + 160 ≤ 2^64 := by
    rw [buf,u64_sub_toNat_noWrap (by exact m.space),show (160:Ptr).toNat = 160 by rfl]
    have := s.stackSp.toNat_lt
    omega
  rw [m.derives]
  exact CreateFind.returned room (by decide : (1:Ptr) ≤ 5) m.image b t

theorem existsFound {s : SvmState} {g d sys pid : Ptr} {e : Env} {a p y : Raw}
    (m : Mapping s g d sys pid e a p y) (b : UInt8)
    (lookup : e.derive [Creation.seed "cfg"] = some (p.account.key,b)) :
    ∃ t, Create.find d pid (buf s) 1 (args s) = .ok b t := by
  have h := lookup
  rw [m.derives] at h
  have witness : ∃ u, search s pid = .ok 0 u := by
    cases eq : search s pid with
    | err => rw [eq] at h;contradiction
    | ok rc u =>
      rw [eq,CreateFind.result] at h
      split at h
      · next zero => exact ⟨u,by rw [zero]⟩
      · contradiction
  obtain ⟨u,step⟩ := witness
  exact ⟨_,(found m b _).mpr ⟨lookup,u,step,rfl⟩⟩

def Writes (s post : SvmState) (g d pid : Ptr) (e : Env) (a out : Raw) : Prop :=
  ∃ t, Allocated t g d pid 42 a.account.key e.runtime.clearing (funds s g) (cost s 42) ∧
    StoreImage.Updated t post (AccountView.dataPtr d) out.data

theorem commit {s post : SvmState} {g d sys pid : Ptr} {e : Env} {a p y : Raw}
    (m : Mapping s g d sys pid e a p y)
    (ok : Create.protocol g d sys pid s = .ok () post) :
    cost s 42 ≤ funds s g ∧ ∃ out, Creation.dispatch e ix [a,p,y] = some [a,out,y] ∧
      Writes s post g d pid e a out := by
  obtain ⟨ready,b,t,find,step⟩ := (run m.input post).mp ok
  obtain ⟨lookup,u,call,rfl⟩ := (found m b t).mp find
  simp only [tail,bind_ok_iff,OwnerContext.one] at step
  obtain ⟨w,invoke,v,auth,save⟩ := step
  obtain ⟨enough,account⟩ := created (m.system ready b lookup u call) invoke
  unfold cost at enough account
  rw [m.schedule u call] at enough account
  have key : KeyAt w (AccountView.keyPtr g) a.account.key := account.signer.bytes.data
  obtain ⟨localGov,rfl⟩ := (CreateFresh.governance key).mp auth
  obtain ⟨out,written,changes⟩ := CreateStore.saved account.zero (by simp [Creation.zeros])
    account.signer m.separate b
  rw [written] at save
  cases save
  exact ⟨enough,initialized e a p b,(host ..).mpr ⟨ready,localGov,b,lookup,rfl⟩,_,account,changes⟩

def Allowed (s : SvmState) (g : Ptr) (e : Env) (a p y : Raw) :=
  cost s 42 ≤ funds s g ∧ ∃ out, Creation.dispatch e ix [a,p,y] = some [a,out,y]

theorem accepted {s : SvmState} {g d sys pid : Ptr} {e : Env} {a p y : Raw}
    (m : Mapping s g d sys pid e a p y) :
    (∃ post, Create.protocol g d sys pid s = .ok () post) ↔ Allowed s g e a p y := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨enough,out,h,_⟩ := commit m ok
    exact ⟨enough,out,h⟩
  · rintro ⟨enough,out,hostOk⟩
    obtain ⟨ready,authorized,b,lookup,_⟩ := (host ..).mp hostOk
    obtain ⟨t,find⟩ := existsFound m b lookup
    obtain ⟨_,u,call,rfl⟩ := (found m b t).mp find
    have bank := m.system ready b lookup u call
    have price : cost (after s u) 42 = cost s 42 := by unfold cost;rw [m.schedule u call]
    obtain ⟨w,invoke⟩ := (funded bank).mpr (by rw [price];exact enough)
    have account := (created bank invoke).2
    have key : KeyAt w (AccountView.keyPtr g) a.account.key := account.signer.bytes.data
    obtain ⟨post,written,_⟩ := CreateStore.saved account.zero (by simp [Creation.zeros])
      account.signer m.separate b
    refine ⟨post,(run m.input post).mpr ⟨ready,b,_,find,?_⟩⟩
    simp only [tail,bind_ok_iff,OwnerContext.one]
    exact ⟨w,invoke,w,(CreateFresh.governance key).mpr ⟨authorized,rfl⟩,written⟩

abbrev payer (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 0
abbrev dst (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 1
abbrev system (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 2
abbrev program (i : Ptr) (xs : List SerializedAccSpec) := OwnerPair.program i xs 8

structure Input (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec)
    (e : Env) (a p y : Raw) : Prop where
  serialized : ValidSerializedInput s i xs 8
  count : xs.length = 3
  selector : s.readU64 (OwnerPair.message i xs) = 0x5bca92866afce9bc
  mapping : Mapping s (payer i xs) (dst i xs) (system i xs) (program i xs) e a p y

def Receipt (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env) (a p y : Raw)
    (step : SvmStep Unit) : Prop :=
  match step with
  | .err _ _ => ¬ Allowed s (payer i xs) e a p y ∧ OwnerReceipt.visible s step = s
  | .ok _ t => cost s 42 ≤ funds s (payer i xs) ∧
    ∃ out, Creation.dispatch e ix [a,p,y] = some [a,out,y] ∧
      Writes s t (payer i xs) (dst i xs) (program i xs) e a out

theorem receipt {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {e : Env} {a p y : Raw}
    (link : Input s i xs e a p y) :
    Receipt s i xs e a p y (Create.entry i s) := by
  rw [route link.serialized link.count link.selector]
  cases step : Create.protocol (accPtr i xs 0) (accPtr i xs 1) (accPtr i xs 2)
      (OwnerPair.program i xs 8) s with
  | ok v post => cases v;exact commit link.mapping step
  | err code t =>
    refine ⟨?_,rfl⟩
    intro allow
    obtain ⟨_,ok⟩ := (accepted link.mapping).mpr allow
    unfold payer dst system program at ok
    rw [step] at ok
    contradiction

end Program.CreateReceipt
