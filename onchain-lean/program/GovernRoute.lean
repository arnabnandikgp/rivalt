import OwnerSend
import GovernRevision
import GovernRole

namespace Program.GovernRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance Govern
open OwnerPair (message program)

/-! Parse the three account counts used for governance. In the
five-account branch the selector is read after both address routines. -/

abbrev root (i : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  Govern.authority (accPtr i xs 0) (accPtr i xs 1) (accPtr i xs 2) (program i xs len)
abbrev terms (i : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  marketState (accPtr i xs 2) (accPtr i xs 3) (accPtr i xs 4) (program i xs len)
    (if xs.length = 6 then 6007 else 6004)
abbrev data (i : Ptr) (xs : List SerializedAccSpec) (n : Nat) :=
  AccountView.dataPtr (accPtr i xs n)

def five (i len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  root i xs len
  terms i xs len
  Owner.check (len >= 17)
  let tag ← loadU64 (message i xs) 0
  if tag == 0xb69b8dc86b53af65 then
    setStatus (data i xs 4) (message i xs)
    return ()
  Owner.check (len >= 52 && tag == 0xfc05c976c8bdfceb)
  Govern.configure (data i xs 3) (data i xs 4) (message i xs)
  return ()

theorem marketEntry {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s i xs len) (count : xs.length = 5) :
    Govern.entry i s = five i len xs s := by
  have num : Input.numAccounts i s = .ok 5 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,count]
    rfl
  have parse := hv.parse5_valid (by omega)
  simp only [Govern.entry,five,terms,count,show ¬(5:Nat) = 6 by decide,Bind.bind,SolanaM.bind,num,parse,
    show ((5:UInt64) == 4) = false by decide,Bool.false_eq_true,ite_false,beq_self_eq_true,ite_true]

theorem roleEntry {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s i xs len) (wide : 16 ≤ len) (count : xs.length = 4)
    (tag : s.readU64 (message i xs) = 0x974bd1a862a2df24) :
    Govern.entry i s =
      match root i xs len s with
      | .err code t => .err code t
      | .ok _ t => Govern.role (accPtr i xs 2) (accPtr i xs 3) (program i xs len) (message i xs) t := by
  have num : Input.numAccounts i s = .ok 4 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,count]
    rfl
  have parse := hv.parse4_valid (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  unfold message at tag
  simp only [Govern.entry,Bind.bind,SolanaM.bind,num,parse,decide_eq_true wide,beq_self_eq_true,ite_true,ok,
    loadU64,rawLoadU64,UInt64.add_zero,tag,root,program,message]
  cases Govern.authority (accPtr i xs 0) (accPtr i xs 1) (accPtr i xs 2)
    (afterAccsPtr i xs + 8 + len) s with
  | err => rfl
  | ok _ t =>
    simp only
    cases Govern.role (accPtr i xs 2) (accPtr i xs 3) (afterAccsPtr i xs + 8 + len)
      (afterAccsPtr i xs + 8) t <;> rfl

def six (i len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  root i xs len
  terms i xs len
  Govern.live (data i xs 4)
  Govern.risk (accPtr i xs 2) (accPtr i xs 3) (accPtr i xs 5) (program i xs len)
  revise (data i xs 3) (data i xs 4) (data i xs 5) (message i xs)

theorem revisionEntry {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s i xs len) (wide : 18 ≤ len) (count : xs.length = 6)
    (tag : s.readU64 (message i xs) = 0x9fc6950b7b1ffb52) :
    Govern.entry i s = six i len xs s := by
  have num : Input.numAccounts i s = .ok 6 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,count]
    rfl
  have parse := hv.parse6_valid (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  unfold message at tag
  simp only [Govern.entry,six,terms,count,ite_true,Bind.bind,SolanaM.bind,num,parse,decide_eq_true wide,beq_self_eq_true,ok,
    show ((6:UInt64) == 4) = false by decide,show ((6:UInt64) == 5) = false by decide,
    Bool.false_eq_true,ite_false,loadU64,rawLoadU64,UInt64.add_zero,tag]

theorem marketReady {s t u : SvmState} {i len : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s i xs len) (count : xs.length = 5)
    (auth : root i xs len s = .ok () t) (pair : terms i xs len t = .ok () u) :
    Govern.entry i s =
      if 17 ≤ len then
        if u.readU64 (message i xs) = 0xb69b8dc86b53af65 then
          setStatus (data i xs 4) (message i xs) u
        else if 52 ≤ len ∧ u.readU64 (message i xs) = 0xfc05c976c8bdfceb then
          Govern.configure (data i xs 3) (data i xs 4) (message i xs) u
        else .err Err.invalidAccountData u
      else .err Err.invalidAccountData u := by
  rw [marketEntry hv count]
  by_cases wide : 17 ≤ len
  · simp only [five,Bind.bind,SolanaM.bind,auth,pair,Owner.check,SolanaM.require,
      loadU64,rawLoadU64,UInt64.add_zero,beq_iff_eq,Bool.and_eq_true,decide_eq_true_eq,ge_iff_le,
      wide,ite_true,SolanaM.pure]
    by_cases tag : u.readU64 (message i xs) = 0xb69b8dc86b53af65
    · rw [ite_eq_left tag,ite_eq_left tag]
      simp only [SolanaM.bind]
      cases Govern.setStatus (data i xs 4) (message i xs) u <;> rfl
    rw [ite_eq_right tag,ite_eq_right tag]
    by_cases cfg : 52 ≤ len ∧ u.readU64 (message i xs) = 0xfc05c976c8bdfceb
    · rw [ite_eq_left cfg,ite_eq_left cfg]
      simp only [SolanaM.bind,SolanaM.pure]
      cases Govern.configure (data i xs 3) (data i xs 4) (message i xs) u <;> rfl
    rw [ite_eq_right cfg,ite_eq_right cfg]
    rfl
  simp only [five,Bind.bind,SolanaM.bind,auth,pair,Owner.check,SolanaM.require,
    decide_eq_true_eq,ge_iff_le,wide,ite_false,SolanaM.fail]

end Program.GovernRoute
