import BankActivePost
import ObserveMarkEntry
import ObserveFundedEntry

namespace Program.BankRefreshFields
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority
variable {s t : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {lookup : Derive} {d m st a b f r : Raw} {ev : Bytes} {profile : UInt8}
open ObserveProject

/-! A snapshot refresh can change only publication, terms, and sequence.
In particular the cap, funding, deadline, policy and hold bytes survive. -/
def Kept (a r : Raw) :=
  ∀ i n, (i+n ≤ 79 ∨ 167 ≤ i) → (i+n ≤ 169 ∨ 181 ≤ i) → (i+n ≤ 230 ∨ 238 ≤ i) →
    field r i n = field a i n

structure Updated (m st a f r : Raw) : Prop where
  revision : word r 169 = word st 42
  margins : field r 177 4 = field m 79 4
  source : field r 79 56 = first f
  price : field r 135 32 = field f 54 32
  sequence : (word r 230).toNat = (word a 230).toNat+1
  other : Kept a r

theorem preserved (eq : Kept a r) :
    field r 167 2 = field a 167 2 ∧ field r 181 49 = field a 181 49 ∧
    byte r 213 = byte a 213 ∧ field r 238 5 = field a 238 5 := by
  refine ⟨eq _ _ (by decide) (by decide) (by decide),eq _ _ (by decide) (by decide) (by decide),
    ?_,eq _ _ (by decide) (by decide) (by decide)⟩
  exact congrArg (fun v => UInt8.ofNat (decode v)) (eq 213 1 (by decide) (by decide) (by decide))

theorem update (ms : m.data.length = 83) (ss : st.data.length = 51)
    (fs : f.data.length = 102) (sz : a.data.length = 243) {seq : UInt64}
    (next : Transfer.next (word a 230) = some seq) :
    Updated m st a f (Observation.projected a m st f seq) := by
  obtain ⟨lf,lp,lt⟩ := lengths ms ss fs
  let x := Wire.put a.data 79 (publication f)
  let y := Wire.put x 169 (terms m st)
  have fx : 79+(publication f).length ≤ a.data.length := by omega
  have lx : x.length = 243 := (overwrite _ _ _ fx).1.trans sz
  have fy : 169+(terms m st).length ≤ x.length := by omega
  have ly : y.length = 243 := (overwrite _ _ _ fy).1.trans lx
  have lw : (encode 8 seq.toNat).length = 8 := width ..
  have fw : 230+(encode 8 seq.toNat).length ≤ y.length := by omega
  have old (i n : Nat) (h : i+n ≤ 230 ∨ 238 ≤ i) :
      field (Observation.projected a m st f seq) i n = (y.drop i).take n :=
    outside _ _ _ _ fw (by omega)
  have pub := ObserveFields.parts a.data (first f) (field f 54 32) 79 135 56 32 rfl lf
    (by simp [field,fs]) (by omega)
  have rev := ObserveFields.parts x (field st 42 8) (field m 79 4) 169 177 8 4 rfl
    (by simp [field,ss]) (by simp [field,ms]) (by omega)
  constructor
  · exact congrArg (fun v => UInt64.ofNat (decode v)) ((old 169 8 (by decide)).trans rev.1)
  · exact (old 177 4 (by decide)).trans rev.2
  · rw [old _ _ (by decide),outside _ _ _ _ fy (.inl (by decide))]
    exact pub.1
  · rw [old _ _ (by decide),outside _ _ _ _ fy (.inl (by decide))]
    exact pub.2
  · change (UInt64.ofNat (read (write64 y 230 seq) 230 8)).toNat = _
    rw [read_write64 _ _ _ (by omega),UInt64.ofNat_toNat]
    exact Transfer.next_iff.mp next
  · intro i n before middle last
    rw [old i n last,outside _ _ _ _ fy (by omega),outside _ _ _ _ fx (by omega)]
    rfl

theorem sizes (admit : ObserveAccess.Readable e d m st a profile) :
    m.data.length = 83 ∧ st.data.length = 51 ∧ a.data.length = 243 := by
  obtain ⟨_,⟨market,state⟩,⟨risk,_⟩,_⟩ := admit
  simp only [Governance.market,Governance.state,Governance.risk,Bool.and_eq_true,
    GovernContract.record_iff,and_assoc] at market state risk
  exact ⟨market.1.2.2.1,state.1.2.2.1,risk.1.2.2.1⟩

theorem checked (admit : ObserveAccess.Readable e d m st a profile)
    (yes : Observation.refresh e ObserveFeed.oracle lookup m st a f = some (r,ev)) :
    Updated m st a f r := by
  obtain ⟨ms,ss,sz⟩ := sizes admit
  obtain ⟨feed,_,_,next,rfl,_⟩ := (ObserveRefresh.host ..).mp yes
  exact update ms ss feed.1.2.2.2.2.1 sz next

end Program.BankRefreshFields
