import FundSampleAdmission

namespace Program.FundSampleRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck FundSampleAdmission

abbrev tag : Bytes := [200,146,177,112,25,101,75,45]

def slots (i : Ptr) (xs : List SerializedAccSpec) (size : Ptr := 168) : Slots :=
  ⟨accPtr i xs 0,accPtr i xs 1,accPtr i xs 2,accPtr i xs 3,accPtr i xs 4,accPtr i xs 5,
    accPtr i xs 6,accPtr i xs 7,OwnerPair.message i xs,OwnerPair.program i xs size⟩

abbrev step (p : Slots) (clk : Ptr) := FundSampleTransition.step p.r (AccountView.dataPtr p.m)
  (AccountView.dataPtr p.st) (AccountView.dataPtr p.a) (AccountView.dataPtr p.f)
  (AccountView.dataPtr p.x) p.msg clk

def execute (p : Slots) : SolanaM Unit := do
  FundSampleAdmission.admit p
  let clk ← stackAlloc 40
  Owner.check ((← getClock clk) == 0)
  signer p clk
  step p clk

theorem route {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {ix : Bytes}
    (hv : ValidSerializedInput s i xs 168) (count : xs.length = 8) (len : ix.length = 168)
    (sel : ix.take 8 = tag) (im : BytesAt s (OwnerPair.message i xs) ix) :
    Fund.entry i s = execute (slots i xs) s := by
  have num : Input.numAccounts i s = .ok 8 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,count]
    rfl
  have parse := hv.parse8_valid (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  have head : s.readU64 (OwnerPair.message i xs) = 0x2d4b651970b192c8 :=
    (AccountImage.tagEq im (by omega) _).mpr sel
  unfold OwnerPair.message at head
  have start : Fund.sampleEntry i s = execute (slots i xs) s := by
    simp only [Fund.sampleEntry,Bind.bind,SolanaM.bind,parse,ok,loadU64,rawLoadU64,
      UInt64.add_zero,head,beq_self_eq_true]
    simp only [execute,FundSampleAdmission.admit,step,FundSampleTransition.step,GovernRole.assoc]
    rfl
  simp only [Fund.entry,Bind.bind,SolanaM.bind,num,beq_self_eq_true,ite_true,start]
  cases execute (slots i xs) s <;> rfl

abbrev ptr (t : SvmState) := t.stackSp-40
abbrev start (t : SvmState) := {t with stackSp := ptr t}
def stamped (t : SvmState) := ObserveTime.stamp (start t) (ptr t)

def checkClock (p : Slots) : SolanaM Unit := do
  let clk ← stackAlloc 40
  Owner.check ((← getClock clk) == 0)
  signer p clk
  step p clk

theorem splitRun (s post : SvmState) (p : Slots) :
    execute p s = .ok () post ↔
    ∃ t, FundSampleAdmission.admit p s = .ok () t ∧ checkClock p t = .ok () post := by
  rw [execute,bind_ok_iff,OwnerContext.one]
  rfl

theorem readThen {t u : SvmState} (k : Ptr → SolanaM Unit)
    (ok : getClock (ptr t) (start t) = .ok 0 u) :
    (do
      let clk ← stackAlloc 40
      Owner.check ((← getClock clk) == 0)
      k clk) t = k (ptr t) u := by
  have alloc : stackAlloc 40 t = .ok (ptr t) (start t) := rfl
  have chk : Owner.check true u = .ok () u := rfl
  simp only [Bind.bind,SolanaM.bind,alloc,ok,beq_self_eq_true,chk]

theorem stampedRun {t : SvmState} (p : Slots) (post : SvmState)
    (ok : getClock (ptr t) (start t) = .ok 0 (stamped t)) :
    checkClock p t = .ok () post ↔ ∃ v, signer p (ptr t) (stamped t) = .ok () v ∧
      step p (ptr t) v = .ok () post := by
  have eq : checkClock p t = (signer p (ptr t) >>= fun _ => step p (ptr t)) (stamped t) :=
    readThen (fun clk => signer p clk >>= fun _ => step p clk) ok
  rw [eq,bind_ok_iff,OwnerContext.one]

end Program.FundSampleRoute
