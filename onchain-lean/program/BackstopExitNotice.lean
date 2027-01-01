import BackstopExitSigned

namespace Program.BackstopExitNotice
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open BackstopExitRule
variable {f : Fixed}
open BackstopExitHeader (Slots slots Images)
open StartInput (Input)
variable {q : Slots}
open BackstopExitSigned (Bank)
open BankWire (message)
variable {c : Raw} {now : Int}

structure Notice (now : Int) (c : Raw) : Prop where
  later : now < deadline now c
  positive : 0 < deadline now c
  bound : deadline now c < 2^63
  preserve : (updated now c).take 110 = c.data.take 110
  suffix : (updated now c).drop 127 = c.data.drop 127
  active : (updated now c)[118]? = some 1
  time : Wire.read (updated now c) 110 8 = (deadline now c).toNat
  sequence : Wire.read (updated now c) 119 8 = (word c 119).toNat + 1
  locked : ∀ later, ¬ allowed later {c with data := updated now c}

theorem notice (wide : 127 ≤ c.data.length) (ok : allowed now c) : Notice now c := by
  have limit := ok.2.2.2.1
  have positive : 0 < deadline now c := by
    unfold deadline
    exact Int.add_pos_of_nonneg_of_pos ok.2.1 ok.2.2.1
  have len : (c.data.take 110).length = 110 := by rw [List.length_take];omega
  have part := overwrite c.data (BackstopExitWrite.fields now c) 110
    (by simp only [BackstopExitWrite.fields,List.length_append,width,List.length_cons,List.length_nil];omega)
  have link : Wire.put c.data 110 (BackstopExitWrite.fields now c) = updated now c := by
    simp only [Wire.put,BackstopExitWrite.fields,updated,List.length_append,width,List.length_cons,List.length_nil,
      List.append_assoc]
  rw [link] at part
  have fit : (BackstopExitWrite.fields now c).length = 17 := by
    simp only [BackstopExitWrite.fields,List.length_append,width,List.length_cons,List.length_nil]
  rw [fit] at part
  have body : (updated now c).drop 110 = encode 8 (deadline now c).toNat ++
      [1] ++ encode 8 ((word c 119).toNat+1) ++ c.data.drop 127 := by
    simp only [updated,List.append_assoc]
    have piece := List.drop_left (l₁:=c.data.take 110)
      (l₂:=encode 8 (deadline now c).toNat ++ ([1] ++
        (encode 8 ((word c 119).toNat+1) ++ c.data.drop 127)))
    rw [len] at piece
    exact piece
  have atTime : Wire.read (updated now c) 110 8 = (deadline now c).toNat := by
    rw [Wire.read,body,List.append_assoc,List.append_assoc]
    have piece := List.take_left (l₁:=encode 8 (deadline now c).toNat)
      (l₂:=[1] ++ (encode 8 ((word c 119).toNat+1) ++ c.data.drop 127))
    rw [width] at piece
    rw [piece,roundTrip _ _ (by omega)]
  have endBody : (updated now c).drop 118 = 1 :: (encode 8 ((word c 119).toNat+1) ++ c.data.drop 127) := by
    rw [show 118 = 110+8 by rfl,← List.drop_drop,body,List.append_assoc,List.append_assoc]
    have piece := List.drop_left (l₁:=encode 8 (deadline now c).toNat)
      (l₂:=[1] ++ (encode 8 ((word c 119).toNat+1) ++ c.data.drop 127))
    rw [width] at piece
    exact piece
  refine ⟨by unfold deadline;have := ok.2.2.1;omega,positive,limit,part.2.1,part.2.2.2,
    ?_,atTime,?_,?_⟩
  · have one := congrArg (fun bs => bs[0]?) endBody
    simpa using one
  · rw [Wire.read,show 119 = 118+1 by rfl,← List.drop_drop,endBody,List.drop_succ_cons,List.drop_zero]
    have piece := List.take_left (l₁:=encode 8 ((word c 119).toNat+1)) (l₂:=c.data.drop 127)
    rw [width] at piece
    rw [piece,roundTrip _ _ ok.2.2.2.2]
  · intro later again
    have zero : UInt64.ofNat (Wire.read (updated now c) 110 8) = 0 := again.1
    rw [atTime,← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega),
      UInt64.toNat_zero] at zero
    omega

theorem applied (b : Bank s p len xs rt rows) (op : BackstopExit.entry p s = .ok () t) :
    ∃ f, rows = Fixed.list f [] ∧
      attempt rt (message s p xs len) rows = some (result rt f,payload rt f) ∧
      Notice rt.now f.capacity.raw ∧ BackstopExitEffect.Written s t (slots p len xs) rt f := by
  obtain ⟨f,rfl,good,receipt⟩ := BackstopExitSigned.applied b op
  have head := good.2.2.1
  have ok := good.2.2.2.2
  exact ⟨f,rfl,requested.mpr ⟨good,rfl,rfl⟩,notice head.2.2.2.1.2.1 ok,receipt⟩

end Program.BackstopExitNotice
